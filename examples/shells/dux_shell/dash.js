/// <reference path="../../../docs/script-sdk/denial-shell.d.ts" />
'use strict';

var T = require('./theme.js');

var WEEKDAYS_ZH = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];

function readHiddenDashCards() {
  var list = storage.get('dashHiddenCards', []);
  return Array.isArray(list) ? list : [];
}

function toggleDashCard(id) {
  var cur = readHiddenDashCards().slice();
  var idx = cur.indexOf(id);
  if (idx >= 0) cur.splice(idx, 1);
  else cur.push(id);
  storage.set('dashHiddenCards', cur);
}

function fmtClockHM(ms) {
  if (!ms) return '--:--';
  var d = new Date(Number(ms));
  var hh = d.getHours();
  var mm = d.getMinutes();
  return (hh < 10 ? '0' : '') + hh + ':' + (mm < 10 ? '0' : '') + mm;
}

/**
 * Dux SystemMonitorCard vertical M3 meter bar (Modules/DDash/Overview/SystemMonitorCard.qml).
 */
function buildVerticalMeter(iconNode, valuePct, labelText, color, P) {
  var pct = Math.max(4, Math.min(100, Math.round(Number(valuePct) || 0)));
  var totalH = 96;
  var fillH = Math.max(10, Math.round((pct / 100) * totalH));
  var emptyH = Math.max(0, totalH - fillH);
  return ui.column([
    ui.text(labelText, { fontSize: 10.5, fontWeight: 'semibold', tabularFigures: true, colorRole: P.textMuted }),
    ui.card([
      ui.column([
        emptyH > 0 ? ui.spacer({ height: emptyH, width: 1 }) : null,
        ui.card([], {
          width: 16,
          height: fillH,
          radius: 8,
          cornerRadii: [8, 8, 8, 8],
          padding: 0,
          bgRole: color,
          atomOptions: { exactRadius: true, bleed: true }
        })
      ], { gap: 0, align: 'center' })
    ], {
      width: 16,
      height: totalH,
      radius: 8,
      cornerRadii: [8, 8, 8, 8],
      padding: 0,
      gap: 0,
      align: 'center',
      bgRole: P.surfaceContainerHighest,
      atomOptions: { exactRadius: true, bleed: true }
    }),
    iconNode
  ], { flex: 1, gap: 6, align: 'center' });
}

function metricBarRow(label, pct, color, P) {
  var clamped = Math.max(0, Math.min(100, Math.round(Number(pct) || 0)));
  return ui.column([
    ui.row([
      ui.text(label, { fontSize: 12, fontWeight: 'medium', colorRole: P.text, flex: 1 }),
      ui.text(clamped + '%', { fontSize: 12, fontWeight: 'semibold', tabularFigures: true, colorRole: color })
    ], { gap: 6, align: 'center' }),
    ui.bar({ valueExpr: String(clamped), maxValue: 100, height: 8, colorRole: color })
  ], { gap: 4, align: 'stretch' });
}

/**
 * Dux CalendarOverviewCard (Modules/DDash/Overview/CalendarOverviewCard.qml).
 * Centered "< 2026年 12月 >", Sun..Sat, 6-week grid with dimmed spillover days.
 */
function buildCalendarCard(time, P) {
  var yr = Number(time.year || 2026);
  var mon = Number(time.month || 12);
  var today = Number(time.day || 1);
  var offset = Number(state.get('dashCalOffset', 0) || 0);
  var viewDate = new Date(yr, mon - 1 + offset, 1);
  var vy = viewDate.getFullYear();
  var vm = viewDate.getMonth() + 1;
  var firstWd = viewDate.getDay();
  var daysInMonth = new Date(vy, vm, 0).getDate();
  var prevMonthDays = new Date(vy, vm - 1, 0).getDate();
  var selectedDay = String(state.get('dashCalSelected', '') || '');
  var eventsMap = storage.get('dashCalEvents', {});
  if (!eventsMap || typeof eventsMap !== 'object') eventsMap = {};

  var header = ui.row([
    ui.card([
      ui.icon('chevron.left', { fontSize: 13, colorRole: P.text })
    ], {
      width: 30, height: 30, radius: 15, cornerRadii: [15, 15, 15, 15], padding: 0, align: 'center',
      bgRole: P.surfaceContainerHigh, borderWidth: 0,
      atomOptions: { exactRadius: true, ripple: true, bleed: true },
      onTap: function () { state.set('dashCalOffset', offset - 1); }
    }),
    ui.spacer(1),
    ui.card([
      ui.text(vy + '年 ' + vm + '月', { fontSize: 14, fontWeight: 'semibold', colorRole: P.text })
    ], {
      height: 30, radius: 15, cornerRadii: [15, 15, 15, 15], padding: 8, align: 'center',
      bgRole: 'none', borderWidth: 0, atomOptions: { exactRadius: true, bleed: true },
      onTap: function () { state.set('dashCalOffset', 0); }
    }),
    ui.spacer(1),
    ui.card([
      ui.icon('chevron.right', { fontSize: 13, colorRole: P.text })
    ], {
      width: 30, height: 30, radius: 15, cornerRadii: [15, 15, 15, 15], padding: 0, align: 'center',
      bgRole: P.surfaceContainerHigh, borderWidth: 0,
      atomOptions: { exactRadius: true, ripple: true, bleed: true },
      onTap: function () { state.set('dashCalOffset', offset + 1); }
    })
  ], { gap: 4, align: 'center' });

  var wdRow = ui.row(
    ['日', '一', '二', '三', '四', '五', '六'].map(function (w) {
      return ui.card([
        ui.text(w, { fontSize: 11, fontWeight: 'medium', colorRole: P.textMuted })
      ], {
        flex: 1, height: 20, radius: 4, cornerRadii: [4, 4, 4, 4], padding: 0, align: 'center',
        bgRole: 'none', borderWidth: 0, atomOptions: { exactRadius: true, bleed: true }
      });
    }),
    { gap: 2, align: 'center' }
  );

  var cells = [];
  for (var p = firstWd - 1; p >= 0; p--) cells.push({ day: prevMonthDays - p, outside: true });
  for (var d = 1; d <= daysInMonth; d++) cells.push({ day: d, outside: false });
  var nextDay = 1;
  while (cells.length < 42) cells.push({ day: nextDay++, outside: true });

  var weekRows = [];
  for (var r = 0; r < 42; r += 7) {
    var rowKids = [];
    for (var c = 0; c < 7; c++) {
      (function (cell) {
        if (cell.outside) {
          rowKids.push(
            ui.card([
              ui.text(String(cell.day), {
                fontSize: 11.5, tabularFigures: true, colorRole: T.withAlpha(P.textMuted, 0.34)
              })
            ], {
              flex: 1, height: 28, radius: 14, cornerRadii: [14, 14, 14, 14], padding: 0, align: 'center',
              bgRole: 'none', borderWidth: 0, atomOptions: { exactRadius: true, bleed: true }
            })
          );
          return;
        }
        var dv = cell.day;
        var key = vy + '-' + vm + '-' + dv;
        var isToday = offset === 0 && dv === today;
        var isSel = selectedDay === key;
        var hasEv = Array.isArray(eventsMap[key]) && eventsMap[key].length > 0;
        rowKids.push(
          ui.card([
            ui.column([
              ui.text(String(dv), {
                fontSize: 12,
                fontWeight: isToday || isSel ? 'bold' : 'medium',
                tabularFigures: true,
                colorRole: isToday ? P.onPrimary : (isSel ? P.onSecondaryContainer : P.text)
              }),
              hasEv
                ? ui.card([], {
                    width: 10, height: 2, radius: 1, cornerRadii: [1, 1, 1, 1], padding: 0,
                    bgRole: isToday ? P.onPrimary : P.primary, atomOptions: { exactRadius: true, bleed: true }
                  })
                : null
            ], { gap: 1, align: 'center' })
          ], {
            flex: 1, height: 28, radius: 14, cornerRadii: [14, 14, 14, 14], padding: 0, align: 'center',
            bgRole: isToday ? P.primary : (isSel ? P.secondaryContainer : 'none'), borderWidth: 0,
            atomOptions: { exactRadius: true, ripple: true, bleed: true },
            onTap: function () { state.set('dashCalSelected', isSel ? '' : key); }
          })
        );
      })(cells[r + c]);
    }
    weekRows.push(ui.row(rowKids, { gap: 2, align: 'center' }));
  }

  var kids = [header, wdRow].concat(weekRows);
  if (selectedDay) {
    var dayNotes = Array.isArray(eventsMap[selectedDay]) ? eventsMap[selectedDay] : [];
    kids.push(
      ui.divider({ opacity: 0.14 }),
      ui.text('日程 ' + selectedDay + ' (' + dayNotes.length + ')', { fontSize: 11.5, fontWeight: 'semibold', colorRole: P.primary }),
      ui.input({
        id: 'dux_pack_cal_input',
        placeholder: '输入日程并回车保存…',
        value: String(state.get('dashCalDraft', '') || ''),
        onChanged: function (p) { state.set('dashCalDraft', String((p && p.value) || '')); },
        onSubmit: function (p) {
          var txt = String((p && p.value) || state.get('dashCalDraft', '') || '').trim();
          if (!txt) return;
          var nextMap = Object.assign({}, eventsMap);
          var list = Array.isArray(nextMap[selectedDay]) ? nextMap[selectedDay].slice() : [];
          list.push(txt);
          nextMap[selectedDay] = list;
          storage.set('dashCalEvents', nextMap);
          state.set('dashCalDraft', '');
        }
      })
    );
    for (var n = 0; n < Math.min(3, dayNotes.length); n++) {
      (function (idx, text) {
        kids.push(
          ui.row([
            ui.text('- ' + text, { fontSize: 11.5, colorRole: P.text, flex: 1 }),
            ui.button({
              icon: 'xmark', padding: 3, radius: 6, bgRole: P.surfaceContainerHigh, colorRole: P.textMuted,
              onTap: function () {
                var nextMap = Object.assign({}, eventsMap);
                var list = Array.isArray(nextMap[selectedDay]) ? nextMap[selectedDay].slice() : [];
                list.splice(idx, 1);
                nextMap[selectedDay] = list;
                storage.set('dashCalEvents', nextMap);
              }
            })
          ], { gap: 6, align: 'center' })
        );
      })(n, dayNotes[n]);
    }
  }

  return T.bentoCard(kids, { id: 'dash_card_calendar', radius: 18, padding: 12, gap: 5 }, P);
}

/**
 * Exact 1:1 Dux OverviewTab (Common/settings/SettingsSpec.js:1015-1043).
 */
function buildOverviewTab(bus, notifBuilder, editMode, P) {
  var time = bus.time || {};
  var tel = bus.telemetry || {};
  var media = bus.media || {};
  var weather = bus.weather || {};
  var rightMode = String(storage.get('dashRightPane', 'notifications') || 'notifications');
  var clockStyle = String(storage.get('dashClockStyle', 'digital') || 'digital');
  var hidden = readHiddenDashCards();
  var isCardShown = function (id) { return hidden.indexOf(id) < 0; };

  var hhmm = String(time.hhmm || (time.hhmmss ? String(time.hhmmss).slice(0, 5) : '00:00'));
  var parts = hhmm.split(':');
  var hourNum = Number(parts[0] || 0);
  var minNum = Number(parts[1] || 0);
  var yr = Number(time.year || 2026);
  var mon = Number(time.month || 12);
  var day = Number(time.day || 1);
  var dObj = new Date(yr, Math.max(0, mon - 1), day);
  var dateStr = (WEEKDAYS_ZH[dObj.getDay()] || '') + ' ' + mon + '月' + day + '日';

  // Row 1 Left: ClockCard (digital / analog toggle on click!) + WeatherOverviewCard
  var clockInner = clockStyle === 'analog'
    ? ui.row([
        T.analogClockFace(hourNum, minNum, 64, P),
        ui.column([
          ui.text(hhmm, { fontSize: 20, fontWeight: 'bold', tabularFigures: true, colorRole: P.primary }),
          ui.text(dateStr, { fontSize: 11.5, colorRole: P.textMuted })
        ], { gap: 2, align: 'start', flex: 1 })
      ], { gap: 12, align: 'center' })
    : ui.column([
        ui.text(hhmm, { fontSize: 34, fontWeight: 'bold', tabularFigures: true, colorRole: P.primary }),
        ui.text(dateStr, { fontSize: 12, fontWeight: 'medium', colorRole: P.textMuted })
      ], { gap: 2, align: 'start' });

  var clockCard = T.bentoCard([clockInner], {
    id: 'dash_card_clock',
    flex: 2,
    height: 94,
    radius: 18,
    padding: 14,
    bgRole: P.surfaceContainer,
    onTap: function () { storage.set('dashClockStyle', clockStyle === 'analog' ? 'digital' : 'analog'); }
  }, P);

  var weatherCard = T.bentoCard([
    ui.column([
      ui.row([
        ui.icon(weather.iconName || 'sun.max.fill', { fontSize: 19, colorRole: P.primary }),
        ui.text(
          weather.available ? ((weather.tempDisplay !== undefined ? weather.tempDisplay : weather.tempC) + (weather.unitSymbol || '°C')) : '--°',
          { fontSize: 20, fontWeight: 'bold', tabularFigures: true, colorRole: P.text }
        )
      ], { gap: 6, align: 'center' }),
      ui.text(weather.condition || weather.city || '天气', {
        fontSize: 11.5, colorRole: P.textMuted, maxLines: 1
      })
    ], { gap: 6, align: 'start' })
  ], {
    id: 'dash_card_weather',
    flex: 1,
    height: 94,
    radius: 18,
    padding: 14,
    bgRole: P.surfaceContainer,
    onTap: function () { state.set('dashTab', 'weather'); }
  }, P);

  // Row 5 Left: MediaOverviewCard with Dux expressive wavy seekbar
  var mediaCard = T.bentoCard([
    ui.row([
      media.artUrl
        ? ui.image(media.artUrl, { width: 48, height: 48, radius: 14 })
        : ui.card([
            ui.icon('media', { fontSize: 18, colorRole: P.onPrimaryContainer })
          ], {
            width: 48, height: 48, radius: 14, cornerRadii: [14, 14, 14, 14], padding: 0, align: 'center',
            bgRole: P.primaryContainer, atomOptions: { exactRadius: true, bleed: true }
          }),
      ui.column([
        ui.text(media.available && media.title ? T.trunc(media.title, 22) : '暂无媒体播放', {
          fontSize: 13, fontWeight: 'semibold', colorRole: P.text, maxLines: 1
        }),
        ui.text(media.artist || 'MPRIS 媒体播放器', {
          fontSize: 11, colorRole: P.textMuted, maxLines: 1
        }),
        ui.bar({
          valueExpr: String(Math.round((Number(media.progress) || 0) * 100)),
          maxValue: 100,
          barStyle: 'wavy',
          height: 6,
          colorRole: P.primary
        })
      ], { gap: 4, align: 'stretch', flex: 1 }),
      ui.row([
        ui.card([
          ui.icon('backward.fill', { fontSize: 12, colorRole: P.text })
        ], {
          width: 30, height: 30, radius: 15, cornerRadii: [15, 15, 15, 15], padding: 0, align: 'center',
          bgRole: P.surfaceContainerHigh, borderWidth: 0, atomOptions: { exactRadius: true, ripple: true, bleed: true }, onTap: 'media.prev'
        }),
        ui.card([
          ui.icon(media.playing ? 'pause.fill' : 'play.fill', { fontSize: 14, colorRole: P.onPrimary })
        ], {
          width: 38, height: 38, radius: 19, cornerRadii: [19, 19, 19, 19], padding: 0, align: 'center',
          bgRole: P.primary, borderWidth: 0, atomOptions: { exactRadius: true, ripple: true, bleed: true }, onTap: 'media.play_pause'
        }),
        ui.card([
          ui.icon('forward.fill', { fontSize: 12, colorRole: P.text })
        ], {
          width: 30, height: 30, radius: 15, cornerRadii: [15, 15, 15, 15], padding: 0, align: 'center',
          bgRole: P.surfaceContainerHigh, borderWidth: 0, atomOptions: { exactRadius: true, ripple: true, bleed: true }, onTap: 'media.next'
        })
      ], { gap: 5, align: 'center' })
    ], { gap: 10, align: 'center' })
  ], { id: 'dash_card_media', radius: 18, padding: 11, bgRole: P.surfaceContainer }, P);

  var leftCards = [];
  if (isCardShown('clock') || isCardShown('weather')) {
    leftCards.push(
      ui.row([
        isCardShown('clock') ? clockCard : null,
        isCardShown('weather') ? weatherCard : null
      ], { gap: 8, align: 'center' })
    );
  }
  if (isCardShown('calendar')) leftCards.push(buildCalendarCard(time, P));
  if (isCardShown('media')) leftCards.push(mediaCard);

  var leftColumn = ui.column(leftCards, { flex: 3, gap: 8, align: 'stretch' });

  // Right 3 cols: clean NotificationsOverviewCard (NO jammed utility buttons!) or User + SystemMonitorCard
  var rightColumn;
  if (rightMode === 'system') {
    var host = tel.host || {};
    var cpuP = tel.cpu ? Math.round(Number(tel.cpu.percent || 0)) : 0;
    var tempV = tel.cpu && tel.cpu.tempC !== undefined ? Math.round(Number(tel.cpu.tempC)) : 45;
    var ramP = tel.memory ? Math.round(Number(tel.memory.ramPercent || 0)) : 0;
    var diskP = tel.rootDisk ? Math.round(Number(tel.rootDisk.usedPercent || 0)) : 0;
    var userName = String(host.user || 'xinyang');
    rightColumn = ui.column([
      T.bentoCard([
        ui.row([
          ui.card([
            ui.text(userName.slice(0, 1).toUpperCase(), { fontSize: 18, fontWeight: 'bold', colorRole: P.onPrimaryContainer })
          ], {
            width: 48, height: 48, radius: 24, cornerRadii: [24, 24, 24, 24], padding: 0, align: 'center',
            bgRole: P.primaryContainer, atomOptions: { exactRadius: true, bleed: true }
          }),
          ui.column([
            ui.text(userName, { fontSize: 15, fontWeight: 'bold', colorRole: P.text }),
            ui.text(String(host.hostname || 'sheng') + '  ' + String(host.compositor || 'deniald'), { fontSize: 11.5, colorRole: P.textMuted }),
            host.uptime ? ui.text('运行 ' + host.uptime, { fontSize: 11, colorRole: P.textMuted }) : null
          ], { gap: 2, align: 'start', flex: 1 })
        ], { gap: 10, align: 'center' })
      ], { radius: 18, padding: 14 }, P),
      T.bentoCard([
        ui.row([
          ui.text('系统监控', { fontSize: 13.5, fontWeight: 'semibold', colorRole: P.text, flex: 1 }),
          ui.button('详细', {
            fontSize: 11, padding: 5, radius: 10, bgRole: P.secondaryContainer, colorRole: P.onSecondaryContainer,
            onTap: { id: 'surface.toggle', params: { surfaceId: 'dux_shell.sysmon' } }
          })
        ], { gap: 6, align: 'center' }),
        ui.row([
          buildVerticalMeter(T.cpuIcon(14, cpuP >= 80 ? P.error : P.primary), cpuP, cpuP + '%', cpuP >= 80 ? P.error : P.primary, P),
          buildVerticalMeter(ui.icon('bolt.fill', { fontSize: 14, colorRole: tempV >= 85 ? P.error : P.tertiary }), Math.min(100, tempV), tempV + '°', tempV >= 85 ? P.error : P.tertiary, P),
          buildVerticalMeter(T.ramIcon(14, ramP >= 85 ? P.warning : P.secondary), ramP, ramP + '%', ramP >= 85 ? P.warning : P.secondary, P),
          buildVerticalMeter(T.diskIcon(14, diskP >= 90 ? P.error : P.primary), diskP, diskP + '%', diskP >= 90 ? P.error : P.primary, P)
        ], { gap: 10, align: 'center' }),
        ui.divider({ opacity: 0.14 }),
        ui.row([
          ui.text('↓ ' + ((tel.network && tel.network.rxLabel) || '0 KB/s'), { fontSize: 11.5, colorRole: P.primary, flex: 1 }),
          ui.text('↑ ' + ((tel.network && tel.network.txLabel) || '0 KB/s'), { fontSize: 11.5, colorRole: P.secondary })
        ], { gap: 8, align: 'center' })
      ], { radius: 18, padding: 14, gap: 10 }, P)
    ], { flex: 3, gap: 8, align: 'stretch' });
  } else {
    rightColumn = ui.column([
      T.bentoCard([
        notifBuilder(bus, true, P)
      ], { id: 'dash_card_notifications', radius: 18, padding: 14, gap: 8 }, P)
    ], { flex: 3, gap: 8, align: 'stretch' });
  }

  // Edit bar appears ONLY when top-right DashPageActions edit toggle is active!
  var editToolbar = editMode
    ? T.bentoCard([
        ui.row([
          ui.row(
            [
              { id: 'clock', label: '时钟' },
              { id: 'weather', label: '天气' },
              { id: 'calendar', label: '日历' },
              { id: 'media', label: '媒体' }
            ].map(function (c) {
              var on = isCardShown(c.id);
              return ui.button((on ? '✓ ' : '+ ') + c.label, {
                fontSize: 11.5, padding: 6, radius: 10,
                bgRole: on ? P.secondaryContainer : P.surfaceContainerHigh,
                colorRole: on ? P.onSecondaryContainer : P.textMuted,
                onTap: function () { toggleDashCard(c.id); }
              });
            }),
            { gap: 5, align: 'center', flex: 1 }
          ),
          ui.button(rightMode === 'notifications' ? '右栏：通知' : '右栏：系统', {
            fontSize: 11.5, padding: 6, radius: 10, bgRole: P.primaryContainer, colorRole: P.onPrimaryContainer,
            onTap: function () { storage.set('dashRightPane', rightMode === 'notifications' ? 'system' : 'notifications'); }
          }),
          ui.button(clockStyle === 'analog' ? '表盘：模拟' : '表盘：数字', {
            fontSize: 11.5, padding: 6, radius: 10, bgRole: P.surfaceContainerHigh, colorRole: P.text,
            onTap: function () { storage.set('dashClockStyle', clockStyle === 'analog' ? 'digital' : 'analog'); }
          })
        ], { gap: 6, align: 'center' })
      ], { radius: 14, padding: 8, bgRole: P.surfaceContainer }, P)
    : null;

  return ui.column([
    editToolbar,
    ui.row([leftColumn, rightColumn], { gap: 8, align: 'start' })
  ], { gap: 8, align: 'stretch' });
}

/**
 * Exact 1:1 Dux MediaPlayerTab (Modules/DDash/Media/MaterialChrome.qml):
 * 2-column Material Media Chrome:
 *   Left: Player identity, oversized bold Track Title, Artist, wavy seekbar,
 *         transport buttons, live audio spectrum.
 *   Right: Large 180x180 album art / vinyl disc, toggleable into synced Lyrics!
 */
function buildMediaTab(bus, P) {
  var media = bus.media || {};
  var lyrics = bus.lyrics || {};
  var showLyrics = state.get('dashMediaLyrics', false) === true;

  var rightVisual = showLyrics
    ? T.bentoCard([
        ui.text('同步歌词', { fontSize: 11.5, fontWeight: 'semibold', colorRole: P.textMuted }),
        lyrics.available && lyrics.current
          ? ui.column([
              lyrics.prev ? ui.text(lyrics.prev, { fontSize: 12, colorRole: P.textMuted, maxLines: 2 }) : null,
              ui.text(lyrics.current, { fontSize: 15, fontWeight: 'bold', colorRole: P.primary, maxLines: 3 }),
              lyrics.next ? ui.text(lyrics.next, { fontSize: 12, colorRole: P.textMuted, maxLines: 2 }) : null
            ], { gap: 8, align: 'center' })
          : ui.text('播放带同步歌词的曲目时将自动滚动显示', { fontSize: 12, colorRole: P.textMuted })
      ], { width: 210, height: 210, radius: 24, padding: 16, gap: 10, bgRole: P.surfaceContainerHigh }, P)
    : ui.card([
        media.artUrl
          ? ui.image(media.artUrl, { width: 196, height: 196, radius: 28 })
          : T.vinylArtPlaceholder(184, P)
      ], {
        width: 210, height: 210, radius: 28, cornerRadii: [28, 28, 28, 28], padding: 0, align: 'center',
        bgRole: P.surfaceContainerHigh, borderWidth: 0, atomOptions: { exactRadius: true, bleed: true }
      });

  return ui.column([
    T.bentoCard([
      ui.row([
        ui.column([
          ui.row([
            ui.text(String(media.playerName || 'MPRIS 播放器'), { fontSize: 12, fontWeight: 'medium', colorRole: P.textMuted, flex: 1 }),
            ui.button(showLyrics ? '封面' : '歌词', {
              fontSize: 11.5, padding: 6, radius: 12,
              bgRole: showLyrics ? P.primary : P.surfaceContainerHigh,
              colorRole: showLyrics ? P.onPrimary : P.text,
              onTap: function () { state.set('dashMediaLyrics', !showLyrics); }
            })
          ], { gap: 8, align: 'center' }),
          ui.spacer({ height: 8 }),
          ui.text(media.title || '暂无媒体播放', { fontSize: 22, fontWeight: 'bold', colorRole: P.text, maxLines: 2 }),
          ui.text(media.artist || '打开任意音乐或视频播放器即可同步控制', { fontSize: 13, colorRole: P.textMuted, maxLines: 1 }),
          ui.spacer({ height: 10 }),
          ui.bar({
            valueExpr: String(Math.round((Number(media.progress) || 0) * 100)),
            maxValue: 100,
            barStyle: 'wavy',
            height: 10,
            colorRole: P.primary
          }),
          ui.spacer({ height: 10 }),
          ui.row([
            ui.card([
              ui.icon('backward.fill', { fontSize: 16, colorRole: P.text })
            ], {
              width: 42, height: 42, radius: 21, cornerRadii: [21, 21, 21, 21], padding: 0, align: 'center',
              bgRole: P.surfaceContainerHigh, borderWidth: 0, atomOptions: { exactRadius: true, ripple: true, bleed: true }, onTap: 'media.prev'
            }),
            ui.card([
              ui.icon(media.playing ? 'pause.fill' : 'play.fill', { fontSize: 20, colorRole: P.onPrimary })
            ], {
              width: 56, height: 46, radius: 23, cornerRadii: [23, 23, 23, 23], padding: 0, align: 'center',
              bgRole: P.primary, borderWidth: 0, atomOptions: { exactRadius: true, ripple: true, bleed: true }, onTap: 'media.play_pause'
            }),
            ui.card([
              ui.icon('forward.fill', { fontSize: 16, colorRole: P.text })
            ], {
              width: 42, height: 42, radius: 21, cornerRadii: [21, 21, 21, 21], padding: 0, align: 'center',
              bgRole: P.surfaceContainerHigh, borderWidth: 0, atomOptions: { exactRadius: true, ripple: true, bleed: true }, onTap: 'media.next'
            }),
            ui.spacer(1),
            ui.card([
              ui.icon('speaker.slash', { fontSize: 15, colorRole: P.textMuted })
            ], {
              width: 38, height: 38, radius: 19, cornerRadii: [19, 19, 19, 19], padding: 0, align: 'center',
              bgRole: P.surfaceContainerHigh, borderWidth: 0, atomOptions: { exactRadius: true, ripple: true, bleed: true }, onTap: 'audio.toggle_mute'
            })
          ], { gap: 8, align: 'center' })
        ], { flex: 1, gap: 4, align: 'stretch' }),
        rightVisual
      ], { gap: 18, align: 'center' })
    ], { radius: 20, padding: 18, bgRole: P.surfaceContainer }, P),
    T.bentoCard([
      ui.atom('media.spectrum_bars', { height: 44 })
    ], { radius: 18, padding: 12, bgRole: P.surfaceContainer }, P)
  ], { gap: 10, align: 'stretch' });
}

/**
 * Exact 1:1 Dux WeatherTab (Modules/DDash/WeatherTab.qml):
 *   Row 1: Conditions hero (tonal primaryContainer) + Readings 2x2 grid (feelsLike, humidity, wind, UV/sun)
 *   Row 2: Hourly 24h strip (real bus.weather.hourly!)
 *   Row 3: 7-day daily forecast cards
 */
function buildWeatherTab(bus, P) {
  var w = bus.weather || {};
  var hourly = Array.isArray(w.hourly) ? w.hourly.slice(0, 8) : [];
  var daily = Array.isArray(w.daily) ? w.daily.slice(0, 7) : [];
  var unit = w.unitSymbol || '°C';
  var curTemp = w.tempDisplay !== undefined ? w.tempDisplay : w.tempC;

  function readingCell(label, val, iconName) {
    return T.bentoCard([
      ui.row([
        ui.icon(iconName, { fontSize: 13, colorRole: P.primary }),
        ui.text(label, { fontSize: 11, colorRole: P.textMuted })
      ], { gap: 5, align: 'center' }),
      ui.text(val, { fontSize: 15, fontWeight: 'semibold', tabularFigures: true, colorRole: P.text })
    ], { flex: 1, radius: 14, padding: 10, gap: 4, bgRole: P.surfaceContainerHigh }, P);
  }

  var conditionsCard = T.bentoCard([
    ui.row([
      ui.icon(w.iconName || 'sun.max.fill', { fontSize: 44, colorRole: P.onPrimaryContainer }),
      ui.column([
        ui.text(w.available ? (curTemp + unit) : '--°', { fontSize: 32, fontWeight: 'bold', tabularFigures: true, colorRole: P.onPrimaryContainer }),
        ui.text((w.condition || '获取中') + '  ' + (w.city || ''), { fontSize: 13, fontWeight: 'medium', colorRole: T.withAlpha(P.onPrimaryContainer, 0.86) }),
        w.highC !== undefined && w.lowC !== undefined
          ? ui.text('最高 ' + w.highC + '°  最低 ' + w.lowC + '°', { fontSize: 11.5, colorRole: T.withAlpha(P.onPrimaryContainer, 0.78) })
          : null
      ], { gap: 2, align: 'start', flex: 1 })
    ], { gap: 14, align: 'center' })
  ], { flex: 1, radius: 18, padding: 16, bgRole: P.primaryContainer }, P);

  var readingsCard = ui.column([
    ui.row([
      readingCell('体感温度', (w.feelsLikeC !== undefined ? w.feelsLikeC : '--') + '°C', 'sun.max.fill'),
      readingCell('相对湿度', (w.humidity !== undefined ? w.humidity : '--') + '%', 'drop.fill')
    ], { gap: 8, align: 'center' }),
    ui.row([
      readingCell('风速', (w.windKmh !== undefined ? w.windKmh : '--') + ' km/h', 'wind'),
      readingCell('日出 / 日落', fmtClockHM(w.sunriseMs) + ' / ' + fmtClockHM(w.sunsetMs), 'clock')
    ], { gap: 8, align: 'center' })
  ], { flex: 1, gap: 8, align: 'stretch' });

  var hourlyCard = T.bentoCard([
    ui.text('未来 8 小时逐时预报', { fontSize: 12, fontWeight: 'semibold', colorRole: P.textMuted }),
    hourly.length > 0
      ? ui.row(
          hourly.map(function (pt) {
            return ui.column([
              ui.text(fmtClockHM(pt.timeMs), { fontSize: 10.5, tabularFigures: true, colorRole: P.textMuted }),
              ui.icon(pt.iconName || 'sun.max.fill', { fontSize: 16, colorRole: P.primary }),
              ui.text(pt.tempC + '°', { fontSize: 12.5, fontWeight: 'semibold', tabularFigures: true, colorRole: P.text })
            ], { flex: 1, gap: 5, align: 'center' });
          }),
          { gap: 4, align: 'center' }
        )
      : ui.text('联网后自动拉取逐时天气', { fontSize: 12, colorRole: P.textMuted })
  ], { radius: 18, padding: 13, gap: 10, bgRole: P.surfaceContainer }, P);

  var dailyCard = T.bentoCard([
    ui.text('未来 7 日天气预报', { fontSize: 12, fontWeight: 'semibold', colorRole: P.textMuted }),
    daily.length > 0
      ? ui.row(
          daily.map(function (pt, idx) {
            return T.bentoCard([
              ui.column([
                ui.text(typeof pt.date === 'string' && pt.date.length >= 10 ? pt.date.slice(5) : ('Day ' + (idx + 1)), { fontSize: 10.5, colorRole: P.textMuted }),
                ui.icon(pt.iconName || 'cloud.sun.fill', { fontSize: 18, colorRole: P.primary }),
                ui.text(pt.highC + '°', { fontSize: 12, fontWeight: 'bold', tabularFigures: true, colorRole: P.text }),
                ui.text(pt.lowC + '°', { fontSize: 10.5, tabularFigures: true, colorRole: P.textMuted })
              ], { gap: 4, align: 'center' })
            ], { flex: 1, radius: 14, padding: 8, bgRole: P.surfaceContainerHigh }, P);
          }),
          { gap: 6, align: 'center' }
        )
      : ui.text('联网后自动拉取 7 日天气预报', { fontSize: 12, colorRole: P.textMuted })
  ], { radius: 18, gap: 10, padding: 13, bgRole: P.surfaceContainer }, P);

  return ui.column([
    ui.row([conditionsCard, readingsCard], { gap: 8, align: 'center' }),
    hourlyCard,
    dailyCard
  ], { gap: 8, align: 'stretch' });
}

function buildWellbeingTab(P) {
  var usage = storage.get('wellbeingAppSecs', {});
  if (!usage || typeof usage !== 'object') usage = {};
  var keys = Object.keys(usage).sort(function (a, b) { return (usage[b] || 0) - (usage[a] || 0); });
  var totalSec = 0;
  for (var i = 0; i < keys.length; i++) totalSec += Number(usage[keys[i]] || 0);
  var fmtMin = function (sec) {
    var m = Math.floor(sec / 60);
    if (m >= 60) return Math.floor(m / 60) + '小时 ' + (m % 60) + '分';
    return m + '分 ' + (sec % 60) + '秒';
  };
  var rows = keys.slice(0, 7).map(function (app) {
    var sec = Number(usage[app] || 0);
    var pct = totalSec > 0 ? Math.round((sec / totalSec) * 100) : 0;
    return metricBarRow(app + ' (' + fmtMin(sec) + ')', pct, P.primary, P);
  });
  return ui.column([
    T.bentoCard([
      ui.row([
        ui.text('数字健康与应用时长', { fontSize: 14, fontWeight: 'semibold', colorRole: P.text, flex: 1 }),
        ui.text(fmtMin(totalSec), { fontSize: 14, fontWeight: 'bold', colorRole: P.primary }),
        ui.button('清零', {
          fontSize: 11, padding: 5, radius: 10, bgRole: P.surfaceContainerHigh, colorRole: P.textMuted,
          onTap: function () { storage.set('wellbeingAppSecs', {}); }
        })
      ], { gap: 8, align: 'center' }),
      rows.length > 0
        ? ui.column(rows, { gap: 9, align: 'stretch' })
        : ui.text('正在按 15 秒周期统计前台活跃应用时长', { fontSize: 12, colorRole: P.textMuted })
    ], { radius: 20, gap: 12, padding: 16 }, P)
  ], { gap: 10, align: 'stretch' });
}

/**
 * Exact 1:1 Dux DDashPopout (Modules/DDash/DDashPopout.qml + DashPageActions.qml):
 * Top M3 NavigationBar (5 tabs) + compact right-edge Edit & Settings action buttons.
 */
function buildDashSurface(ctx, notifBuilder, opts) {
  var P = T.resolveTheme(ctx, opts && opts.themeName);
  var bus = ctx.busData || {};
  var activeTab = String(state.get('dashTab', 'overview') || 'overview');
  var editMode = state.get('dashEditMode', false) === true;

  var navDefs = [
    { id: 'overview', label: '概览', icon: 'square.grid.2x2' },
    { id: 'media', label: '媒体', icon: 'media' },
    { id: 'wallpaper', label: '壁纸', icon: 'paintbrush.fill' },
    { id: 'weather', label: '天气', icon: 'sun.max.fill' },
    { id: 'wellbeing', label: '时长', icon: 'clock' }
  ];

  var navItems = navDefs.map(function (tab) {
    var isSel = activeTab === tab.id;
    return ui.card([
      ui.column([
        ui.card([
          ui.icon(tab.icon, {
            fontSize: 16,
            colorRole: isSel ? P.onSecondaryContainer : P.textMuted
          })
        ], {
          width: 56, height: 30, radius: 15, cornerRadii: [15, 15, 15, 15], padding: 0, align: 'center',
          bgRole: isSel ? P.secondaryContainer : 'none', borderWidth: 0,
          animate: { durationMs: 180, curve: 'fastSpatial' },
          atomOptions: { exactRadius: true, bleed: true }
        }),
        ui.text(tab.label, {
          fontSize: 11.5,
          fontWeight: isSel ? 'semibold' : 'medium',
          colorRole: isSel ? P.primary : P.textMuted
        })
      ], { gap: 4, align: 'center' })
    ], {
      id: 'dash_nav_' + tab.id,
      flex: 1,
      height: 54,
      radius: 14,
      cornerRadii: [14, 14, 14, 14],
      padding: 0,
      align: 'center',
      bgRole: 'none',
      borderWidth: 0,
      atomOptions: { exactRadius: true, ripple: true, bleed: true },
      onTap: function () { state.set('dashTab', tab.id); }
    });
  });

  // Top-right DashPageActions (Edit + Settings circular buttons)
  var pageActions = ui.row([
    activeTab === 'overview'
      ? ui.card([
          ui.icon('slider.horizontal.3', { fontSize: 15, colorRole: editMode ? P.onPrimary : P.textMuted })
        ], {
          id: 'dash_btn_edit',
          width: 36, height: 36, radius: 18, cornerRadii: [18, 18, 18, 18], padding: 0, align: 'center',
          bgRole: editMode ? P.primary : P.surfaceContainerHigh, borderWidth: 0,
          atomOptions: { exactRadius: true, ripple: true, bleed: true },
          onTap: function () { state.set('dashEditMode', !editMode); }
        })
      : null,
    ui.card([
      ui.icon('gear', { fontSize: 15, colorRole: P.textMuted })
    ], {
      id: 'dash_btn_settings',
      width: 36, height: 36, radius: 18, cornerRadii: [18, 18, 18, 18], padding: 0, align: 'center',
      bgRole: P.surfaceContainerHigh, borderWidth: 0,
      atomOptions: { exactRadius: true, ripple: true, bleed: true },
      onTap: { id: 'surface.toggle', params: { surfaceId: 'dux_shell.settings' } }
    })
  ], { gap: 6, align: 'center' });

  var body;
  if (activeTab === 'media') {
    body = buildMediaTab(bus, P);
  } else if (activeTab === 'wallpaper') {
    body = T.bentoCard([ui.atom('wallpaper.gallery')], { radius: 20, padding: 12 }, P);
  } else if (activeTab === 'weather') {
    body = buildWeatherTab(bus, P);
  } else if (activeTab === 'wellbeing') {
    body = buildWellbeingTab(P);
  } else {
    body = buildOverviewTab(bus, notifBuilder, editMode, P);
  }

  return ui.surface({
    id: 'dux_shell.dash',
    slot: 'dashboard',
    role: 'panel',
    enabled: true,
    layer: 'overlay',
    outputs: { scope: 'active' },
    placement: {
      mode: 'anchor',
      anchor: 'topCenter',
      width: 780,
      maxHeight: 680,
      insets: { top: 6, right: 14, bottom: 14, left: 14 }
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
      ui.row([
        ui.row(navItems, { flex: 1, gap: 4, align: 'center' }),
        pageActions
      ], { gap: 8, align: 'center' }),
      ui.divider({ opacity: 0.12 }),
      body
    ], {
      id: 'dux_pack_dash_shell',
      radius: 24,
      padding: 12,
      gap: 10,
      animate: { entrance: 'springPop', durationMs: 200, curve: 'defaultSpatial' }
    }, P)
  });
}

module.exports = {
  buildDashSurface: buildDashSurface
};
