/// <reference path="../../../docs/script-sdk/denial-shell.d.ts" />
'use strict';

/**
 * Builds the 3-column Bento Dashboard (`primaryPanel`, `topCenter`, `width: 780`,
 * `acceptExtensionDashTabs: true`).
 */
function buildForecastStrip(weather) {
  var daily = Array.isArray(weather.daily) ? weather.daily.slice(0, 4) : [];
  if (daily.length === 0) {
    return ui.text('Hourly & 7-day forecast loads automatically via Open-Meteo', {
      zhText: '连接网络后自动加载 24 小时与 7 日天气预报',
      fontSize: 11,
      colorRole: 'secondary'
    });
  }
  return ui.row(
    daily.map(function (pt, idx) {
      var dateLabel = typeof pt.date === 'string' && pt.date.length >= 10
        ? pt.date.slice(5)
        : ('Day ' + (idx + 1));
      return ui.column(
        [
          ui.text(dateLabel, { fontSize: 10, colorRole: 'secondary' }),
          ui.icon(pt.iconName || 'cloud.sun.fill', { fontSize: 14, colorRole: 'accent' }),
          ui.text(String(pt.highC) + '° / ' + String(pt.lowC) + '°', {
            fontSize: 10.5,
            fontWeight: 'semibold',
            tabularFigures: true,
            colorRole: 'primary'
          })
        ],
        { flex: 1, gap: 3, align: 'center' }
      );
    }),
    { gap: 6, align: 'center' }
  );
}

function buildTodayAgendaCard(cal) {
  var events = Array.isArray(cal.todayEvents) && cal.todayEvents.length > 0
    ? cal.todayEvents.slice(0, 3)
    : (cal.nextEvent ? [cal.nextEvent] : []);

  var rows = events.length > 0
    ? events.map(function (ev, i) {
        return ui.row(
          [
            ui.text(String(ev.timeLabel || 'All day'), {
              id: 'bento_agenda_time_' + i,
              fontSize: 11,
              fontWeight: 'semibold',
              tabularFigures: true,
              colorRole: 'accent'
            }),
            ui.text(String(ev.title || 'Event'), {
              id: 'bento_agenda_title_' + i,
              fontSize: 11.5,
              maxLines: 1,
              colorRole: 'primary',
              flex: 1
            })
          ],
          { gap: 8, align: 'center' }
        );
      })
    : [
        ui.text('No remaining events today', {
          zhText: '今日暂无待办日程',
          fontSize: 11.5,
          colorRole: 'secondary'
        })
      ];

  return ui.card(
    [
      ui.row(
        [
          ui.icon('calendar', { fontSize: 13, colorRole: 'accent' }),
          ui.text('Today Agenda (ICS)', {
            zhText: '今日日程 (ICS)',
            fontSize: 12,
            fontWeight: 'semibold',
            colorRole: 'primary',
            flex: 1
          })
        ],
        { gap: 6, align: 'center' }
      ),
      ui.column(rows, { gap: 5, align: 'stretch' })
    ],
    {
      id: 'bento_dash_agenda_card',
      bgRole: 'surface',
      radius: 16,
      padding: 10,
      gap: 8,
      align: 'stretch'
    }
  );
}

function buildVpnNightSummaryCard(vpn, display) {
  var vpnOn = vpn.connected === true;
  var vpnLabel = vpnOn && vpn.activeName
    ? 'VPN: ' + String(vpn.activeName)
    : 'VPN: Disconnected';
  var nightOn = display.nightLight === true;
  var kelvin = Number(display.nightLightKelvin || 4200);
  var nightLabel = nightOn ? ('Night Light ' + kelvin + 'K') : 'Night Light Off';

  return ui.card(
    [
      ui.row(
        [
          ui.icon('vpn', { fontSize: 13, colorRole: vpnOn ? 'ok' : 'secondary' }),
          ui.text(vpnLabel, {
            id: 'bento_dash_vpn_status',
            fontSize: 11.5,
            fontWeight: 'medium',
            maxLines: 1,
            colorRole: 'primary',
            flex: 1
          }),
          ui.button(vpnOn ? 'Off' : 'On', {
            id: 'bento_dash_vpn_btn',
            fontSize: 10.5,
            padding: 4,
            radius: 8,
            bgRole: vpnOn ? 'accent' : 'surface',
            onTap: 'vpn.toggle'
          })
        ],
        { gap: 6, align: 'center' }
      ),
      ui.row(
        [
          ui.icon('moon.fill', { fontSize: 13, colorRole: nightOn ? 'warning' : 'secondary' }),
          ui.text(nightLabel, {
            id: 'bento_dash_night_status',
            fontSize: 11.5,
            maxLines: 1,
            colorRole: 'secondary',
            flex: 1
          })
        ],
        { gap: 6, align: 'center' }
      )
    ],
    {
      id: 'bento_dash_vpn_night_card',
      bgRole: 'surface',
      radius: 16,
      padding: 10,
      gap: 6,
      align: 'stretch'
    }
  );
}

function buildDashboardSurface(ctx) {
  var weather = (ctx.busData && ctx.busData.weather) || {};
  var cal = (ctx.busData && ctx.busData.calendar) || {};
  var vpn = (ctx.busData && ctx.busData.vpn) || {};
  var display = (ctx.busData && ctx.busData.display) || {};

  var leftColumn = ui.column(
    [
      ui.grid(
        [
          ui.atom('wifi.toggle', { style: 'pill' }),
          ui.atom('bluetooth.toggle', { style: 'pill' }),
          ui.atom('focus.toggle', { style: 'pill' }),
          ui.atom('nightlight.toggle', { style: 'pill' })
        ],
        { id: 'bento_dash_toggles', columns: 2, gap: 8 }
      ),
      ui.card(
        [
          ui.atom('audio.slider'),
          ui.atom('display.slider')
        ],
        {
          id: 'bento_dash_sliders',
          bgRole: 'surface',
          radius: 16,
          padding: 10,
          gap: 8,
          align: 'stretch'
        }
      ),
      buildVpnNightSummaryCard(vpn, display)
    ],
    { id: 'bento_dash_col_left', flex: 3, gap: 10, align: 'stretch' }
  );

  var centerColumn = ui.column(
    [
      ui.card(
        [
          ui.atom('media.player'),
          ui.atom('media.spectrum_bars')
        ],
        {
          id: 'bento_dash_media_card',
          bgRole: 'surface',
          radius: 16,
          padding: 10,
          gap: 8,
          align: 'stretch'
        }
      ),
      ui.card(
        [
          ui.atom('weather.summary'),
          ui.divider({ opacity: 0.14 }),
          buildForecastStrip(weather)
        ],
        {
          id: 'bento_dash_weather_card',
          bgRole: 'surface',
          radius: 16,
          padding: 10,
          gap: 8,
          align: 'stretch'
        }
      )
    ],
    { id: 'bento_dash_col_center', flex: 4, gap: 10, align: 'stretch' }
  );

  var rightColumn = ui.column(
    [
      ui.card(
        [ui.atom('calendar.month')],
        {
          id: 'bento_dash_cal_card',
          bgRole: 'surface',
          radius: 16,
          padding: 10,
          align: 'stretch'
        }
      ),
      buildTodayAgendaCard(cal),
      ui.atom('vitals.strip')
    ],
    { id: 'bento_dash_col_right', flex: 3, gap: 10, align: 'stretch' }
  );

  return ui.surface({
    id: 'bento_dash.dashboard',
    slot: 'primaryPanel',
    role: 'panel',
    layer: 'overlay',
    outputs: { scope: 'active' },
    placement: {
      mode: 'anchor',
      anchor: 'topCenter',
      width: 780,
      maxHeight: 620,
      insets: { top: 8, right: 16, bottom: 16, left: 16 }
    },
    lifecycle: {
      dismissOnOutsideTap: true
    },
    chrome: {
      material: 'blur',
      cornerRadius: 20,
      padding: 14,
      edgeAttachment: 'none',
      motion: 'subtle'
    },
    config: {
      exclusiveGroup: 'primary',
      subpageTransition: 'slide'
    },
    root: ui.column(
      [
        ui.atom('system.header', { showBattery: true }),
        ui.tabs(
          [
            ui.row([leftColumn, centerColumn, rightColumn], {
              id: 'bento_dash_tab_overview',
              text: 'Overview',
              zhText: '概览',
              gap: 10,
              align: 'start'
            }),
            ui.column(
              [ui.atom('vitals.monitor')],
              {
                id: 'bento_dash_tab_vitals',
                text: 'Vitals',
                zhText: '系统监测',
                gap: 10,
                align: 'stretch'
              }
            ),
            ui.column(
              [
                ui.atom('weather.summary'),
                ui.card([buildForecastStrip(weather)], {
                  bgRole: 'surface',
                  radius: 16,
                  padding: 12,
                  align: 'stretch'
                })
              ],
              {
                id: 'bento_dash_tab_weather',
                text: 'Weather',
                zhText: '天气预报',
                gap: 10,
                align: 'stretch'
              }
            )
          ],
          {
            id: 'bento_dash_tabs',
            valueExpr: 'state.bento_dash_tab',
            atomOptions: { acceptExtensionDashTabs: true }
          }
        )
      ],
      { id: 'bento_dash_dash_root', gap: 10, align: 'stretch' }
    )
  });
}

exports.buildDashboardSurface = buildDashboardSurface;
