/// <reference path="../../../docs/script-sdk/denial-shell.d.ts" />
'use strict';

/**
 * Builds the borderless giant typography clock + 120fps ambient canvas arc +
 * live ICS next calendar event surface (inspired by Noctalia & iNiR hero shots).
 */
function buildClockCanvasCommands(hour, minute, second, accentHex) {
  var dayFraction = ((hour * 3600 + minute * 60 + second) % 86400) / 86400;
  var minuteFraction = (second % 60) / 60;
  var w = 316;
  var h = 54;
  var cmds = [
    // Subtle ambient baseline track
    {
      kind: 'rrect',
      x: 0,
      y: 26,
      w: w,
      h: 4,
      r: 2,
      fill: '#FFFFFF',
      opacity: 0.16
    },
    // Glowing day-progress gradient bar
    {
      kind: 'linearGradient',
      x: 0,
      y: 26,
      w: Math.max(16, Math.round(w * dayFraction)),
      h: 4,
      r: 2,
      x1: 0,
      y1: 28,
      x2: w,
      y2: 28,
      colors: [accentHex, '#A78BFA', '#F59E0B']
    },
    // Ambient glowing wave crest (Noctalia-inspired horizon curve)
    {
      kind: 'cubic',
      x1: 0,
      y1: 48,
      cx1: w * 0.28,
      cy1: 44 - Math.sin(dayFraction * Math.PI) * 14,
      cx2: w * 0.68,
      cy2: 10 + Math.cos(minuteFraction * Math.PI * 2) * 8,
      x2: w,
      y2: 46,
      stroke: accentHex,
      strokeWidth: 2.2,
      opacity: 0.72
    },
    // Progress orb along the day bar
    {
      kind: 'circle',
      x: Math.max(8, Math.min(w - 8, Math.round(w * dayFraction))),
      y: 28,
      r: 5.5,
      fill: '#FFFFFF',
      stroke: accentHex,
      strokeWidth: 2.5
    }
  ];

  // Minimal 12-hour tick notches
  for (var t = 0; t <= 12; t++) {
    var tx = Math.round((w / 12) * t);
    var major = t % 3 === 0;
    cmds.push({
      kind: 'line',
      x1: tx,
      y1: major ? 15 : 19,
      x2: tx,
      y2: 23,
      stroke: '#FFFFFF',
      strokeWidth: major ? 1.5 : 1.0,
      opacity: major ? 0.45 : 0.22
    });
  }
  return cmds;
}

function buildClockSurface(ctx, opts) {
  var time = (ctx.busData && ctx.busData.time) || {};
  var cal = (ctx.busData && ctx.busData.calendar) || {};
  var hhmm = opts.showSeconds
    ? String(time.hhmmss || time.hhmm || '00:00:00')
    : String(time.hhmm || '00:00');
  var hour = Number(time.hour || 0);
  var minute = Number(time.minute || 0);
  var second = Number(time.second || 0);
  var weekday = String(time.weekday || 'Monday');
  var monthYear = String(time.monthYear || '');
  var day = String(time.day || '');
  var dateLine = weekday + (day ? ', ' + day + ' ' + monthYear : '');

  var nextEv = cal && cal.nextEvent && typeof cal.nextEvent === 'object'
    ? cal.nextEvent
    : null;
  var todayCount = Number(cal.todayCount || 0);
  var agendaTitle = nextEv && nextEv.title
    ? String(nextEv.title)
    : (todayCount > 0 ? todayCount + ' events today' : 'Clear schedule ahead');
  var agendaZhTitle = nextEv && nextEv.title
    ? String(nextEv.title)
    : (todayCount > 0 ? '今日有 ' + todayCount + ' 项日程' : '今日日程空闲');
  var agendaSub = nextEv
    ? String(nextEv.timeLabel || 'Upcoming') +
      (nextEv.location ? ' (' + String(nextEv.location) + ')' : '')
    : (cal.fileCount > 0 ? 'Local ICS synced' : 'Drop .ics files into ~/Calendars');
  var agendaZhSub = nextEv
    ? String(nextEv.timeLabel || '即将开始') +
      (nextEv.location ? ' (' + String(nextEv.location) + ')' : '')
    : (cal.fileCount > 0 ? '本地 ICS 日历已同步' : '将 .ics 文件放入 ~/Calendars 即可同步');

  return ui.surface({
    id: 'desktop_ambient_suite.clock',
    role: 'desktopLayer',
    layer: 'desktopControls',
    xNorm: 0.04,
    yNorm: 0.09,
    pivotX: 0.0,
    pivotY: 0.0,
    width: 348,
    insets: { top: 44, left: 24, right: 24, bottom: 24 },
    material: 'frameless',
    padding: 0,
    clickThrough: false,
    root: ui.column(
      [
        ui.text(hhmm, {
          id: 'ambient_clock_digits',
          fontSize: opts.showSeconds ? 62 : 78,
          fontWeight: 'bold',
          letterSpacing: -2.0,
          tabularFigures: true,
          colorRole: 'custom',
          customColorRgb: 0xF8FAFC
        }),
        ui.text(dateLine, {
          id: 'ambient_clock_date',
          fontSize: 15.5,
          fontWeight: 'medium',
          letterSpacing: 0.4,
          colorRole: 'custom',
          customColorRgb: 0xE2E8F0
        }),
        ui.canvas({
          id: 'ambient_clock_arc',
          width: 316,
          height: 54,
          commands: buildClockCanvasCommands(hour, minute, second, opts.accentHex)
        }),
        ui.card(
          [
            ui.row(
              [
                ui.icon('calendar', { fontSize: 15, colorRole: 'accent' }),
                ui.column(
                  [
                    ui.text(agendaTitle, {
                      id: 'ambient_next_event_title',
                      zhText: agendaZhTitle,
                      fontSize: 13,
                      fontWeight: 'semibold',
                      maxLines: 1,
                      colorRole: 'primary'
                    }),
                    ui.text(agendaSub, {
                      id: 'ambient_next_event_sub',
                      zhText: agendaZhSub,
                      fontSize: 11.5,
                      maxLines: 1,
                      colorRole: 'secondary'
                    })
                  ],
                  { flex: 1, gap: 2, align: 'start' }
                )
              ],
              { gap: 10, align: 'center' }
            )
          ],
          {
            id: 'ambient_agenda_pill',
            bgRole: 'surface',
            radius: 14,
            padding: 10,
            opacity: 0.94
          }
        )
      ],
      { gap: 6, align: 'start' }
    )
  });
}

exports.buildClockSurface = buildClockSurface;
