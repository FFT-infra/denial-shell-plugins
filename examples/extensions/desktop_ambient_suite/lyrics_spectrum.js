/// <reference path="../../../docs/script-sdk/denial-shell.d.ts" />
'use strict';

/**
 * Builds the live synced LRC lyrics + 120fps radial/bar audio spectrum surface
 * driven by `media`, `lyrics`, and `media.spectrum`.
 */
function normalizeBands(rawBands, count, playing, seedPhase) {
  var out = [];
  if (Array.isArray(rawBands) && rawBands.length > 0) {
    for (var i = 0; i < count; i++) {
      var idx = Math.min(rawBands.length - 1, Math.floor((i / count) * rawBands.length));
      var v = Number(rawBands[idx]);
      if (!isFinite(v)) v = 0;
      if (v > 1.0) v = v / 100.0;
      out.push(Math.max(0.08, Math.min(1.0, v)));
    }
    return out;
  }
  for (var j = 0; j < count; j++) {
    var wave = playing
      ? 0.25 + 0.55 * Math.abs(Math.sin(seedPhase + j * 0.45))
      : 0.14 + 0.18 * Math.abs(Math.sin(seedPhase * 0.4 + j * 0.32));
    out.push(Math.max(0.08, Math.min(1.0, wave)));
  }
  return out;
}

function buildBarSpectrumCommands(bands, w, h, accentHex) {
  var cmds = [];
  var n = bands.length;
  var gap = 4;
  var barW = Math.max(4, Math.floor((w - gap * (n - 1)) / n));
  var totalW = n * barW + (n - 1) * gap;
  var offsetX = Math.floor((w - totalW) / 2);

  for (var i = 0; i < n; i++) {
    var bh = Math.max(5, Math.round(bands[i] * (h - 6)));
    var x = offsetX + i * (barW + gap);
    var y = h - bh;
    cmds.push({
      kind: 'rrect',
      x: x,
      y: y,
      w: barW,
      h: bh,
      r: Math.min(4, barW / 2),
      fill: i % 3 === 0 ? accentHex : '#A78BFA',
      opacity: 0.45 + bands[i] * 0.55
    });
  }
  return cmds;
}

function buildRadialSpectrumCommands(bands, w, h, accentHex) {
  var cx = w / 2;
  var cy = h / 2;
  var innerR = Math.min(w, h) * 0.24;
  var maxLen = Math.min(w, h) * 0.24;
  var cmds = [
    {
      kind: 'circle',
      x: cx,
      y: cy,
      r: innerR,
      stroke: accentHex,
      strokeWidth: 1.5,
      opacity: 0.45
    }
  ];
  var n = bands.length;
  for (var i = 0; i < n; i++) {
    var angle = (i / n) * Math.PI * 2 - Math.PI / 2;
    var len = 3 + bands[i] * maxLen;
    cmds.push({
      kind: 'line',
      x1: cx + Math.cos(angle) * (innerR + 2),
      y1: cy + Math.sin(angle) * (innerR + 2),
      x2: cx + Math.cos(angle) * (innerR + 2 + len),
      y2: cy + Math.sin(angle) * (innerR + 2 + len),
      stroke: i % 2 === 0 ? accentHex : '#38BDF8',
      strokeWidth: 2.6,
      cap: 'round',
      opacity: 0.5 + bands[i] * 0.5
    });
  }
  return cmds;
}

function buildLyricsSpectrumSurface(ctx, opts) {
  var media = (ctx.busData && ctx.busData.media) || {};
  var lyrics = (ctx.busData && ctx.busData.lyrics) || {};
  var time = (ctx.busData && ctx.busData.time) || {};

  var available = media.available === true;
  var playing = media.playing === true;
  var title = available && media.title ? String(media.title) : 'Ambient Audio Stage';
  var titleZh = available && media.title ? String(media.title) : '氛围音频舞台';
  var artist = available && media.artist ? String(media.artist) : 'Play music to sync LRC lyrics and spectrum';
  var artistZh = available && media.artist ? String(media.artist) : '播放音乐即可同步实时歌词与音频频谱';

  var currentLine = lyrics.available && lyrics.current
    ? String(lyrics.current)
    : (playing ? 'Listening for synced LRC lyrics' : 'Standby ready for MPRIS playback');
  var currentLineZh = lyrics.available && lyrics.current
    ? String(lyrics.current)
    : (playing ? '正在匹配实时同步歌词' : '等待 MPRIS 媒体播放');
  var nextLine = lyrics.available && lyrics.next
    ? String(lyrics.next)
    : (available && media.album ? String(media.album) : 'PipeWire spectrum + LRCLIB synced');
  var nextLineZh = lyrics.available && lyrics.next
    ? String(lyrics.next)
    : (available && media.album ? String(media.album) : 'PipeWire 频谱与 LRCLIB 歌词就绪');

  var accentHex = (typeof media.artAccentHex === 'string' && media.artAccentHex.length >= 4)
    ? media.artAccentHex
    : opts.accentHex;
  var phase = Number(time.second || 0) * 0.7 + Number(time.minute || 0) * 0.2;
  var isRadial = opts.visualizerStyle === 'radial';
  var bands = normalizeBands(media.spectrum, isRadial ? 28 : 24, playing, phase);
  var canvasW = isRadial ? 120 : 420;
  var canvasH = isRadial ? 72 : 44;
  var canvasCmds = isRadial
    ? buildRadialSpectrumCommands(bands, canvasW, canvasH, accentHex)
    : buildBarSpectrumCommands(bands, canvasW, canvasH, accentHex);

  var headerRow = ui.row(
    [
      ui.icon(playing ? 'speaker.wave.3.fill' : 'sparkles', {
        fontSize: 15,
        colorRole: 'accent'
      }),
      ui.column(
        [
          ui.text(title, {
            id: 'ambient_media_title',
            zhText: titleZh,
            fontSize: 13.5,
            fontWeight: 'semibold',
            maxLines: 1,
            colorRole: 'primary'
          }),
          ui.text(artist, {
            id: 'ambient_media_artist',
            zhText: artistZh,
            fontSize: 11.5,
            maxLines: 1,
            colorRole: 'secondary'
          })
        ],
        { flex: 1, gap: 1, align: 'start' }
      ),
      ui.row(
        [
          ui.button({
            id: 'ambient_media_prev',
            icon: 'backward.fill',
            padding: 6,
            radius: 10,
            bgRole: 'surface',
            onTap: 'media.prev'
          }),
          ui.button({
            id: 'ambient_media_toggle',
            icon: playing ? 'pause.fill' : 'play.fill',
            padding: 6,
            radius: 10,
            bgRole: 'accent',
            onTap: 'media.play_pause'
          }),
          ui.button({
            id: 'ambient_media_next',
            icon: 'forward.fill',
            padding: 6,
            radius: 10,
            bgRole: 'surface',
            onTap: 'media.next'
          })
        ],
        { gap: 4, align: 'center' }
      )
    ],
    { gap: 10, align: 'center' }
  );

  var lyricsBlock = ui.column(
    [
      ui.text(currentLine, {
        id: 'ambient_lyric_current',
        zhText: currentLineZh,
        fontSize: 15,
        fontWeight: 'bold',
        maxLines: 1,
        colorRole: 'primary'
      }),
      ui.text(nextLine, {
        id: 'ambient_lyric_next',
        zhText: nextLineZh,
        fontSize: 12,
        maxLines: 1,
        colorRole: 'secondary'
      })
    ],
    { gap: 3, align: 'start', flex: isRadial ? 1 : undefined }
  );

  var spectrumCanvas = ui.canvas({
    id: 'ambient_spectrum_canvas',
    width: canvasW,
    height: canvasH,
    commands: canvasCmds
  });

  return ui.surface({
    id: 'desktop_ambient_suite.lyrics_spectrum',
    role: 'desktopLayer',
    layer: 'desktopControls',
    xNorm: 0.50,
    yNorm: 0.85,
    pivotX: 0.5,
    pivotY: 1.0,
    width: 452,
    insets: { top: 24, left: 24, right: 24, bottom: 92 },
    material: 'blur',
    cornerRadius: 20,
    padding: 14,
    clickThrough: false,
    root: ui.column(
      [
        headerRow,
        ui.divider({ opacity: 0.14 }),
        isRadial
          ? ui.row([lyricsBlock, spectrumCanvas], { gap: 12, align: 'center' })
          : ui.column([lyricsBlock, spectrumCanvas], { gap: 8, align: 'stretch' })
      ],
      { gap: 10, align: 'stretch' }
    )
  });
}

exports.buildLyricsSpectrumSurface = buildLyricsSpectrumSurface;
