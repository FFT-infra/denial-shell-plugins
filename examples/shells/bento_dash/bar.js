/// <reference path="../../../docs/script-sdk/denial-shell.d.ts" />
'use strict';

/**
 * Builds the Bento Dash segmented/floating top bar with workspaces pill,
 * centered clock + weather + media pill, vitals pill, and live status cluster.
 */
function buildTopBarSurface(ctx, opts) {
  var time = (ctx.busData && ctx.busData.time) || {};
  var weather = (ctx.busData && ctx.busData.weather) || {};
  var media = (ctx.busData && ctx.busData.media) || {};
  var tel = (ctx.busData && ctx.busData.telemetry) || {};
  var notif = (ctx.busData && ctx.busData.notifications) || {};

  var hhmm = String(time.hhmm || '00:00');
  var weekdayShort = String(time.weekday || 'Mon').slice(0, 3);
  var dayStr = String(time.day || '');
  var clockLabel = weekdayShort + (dayStr ? ' ' + dayStr : '') + '  ' + hhmm;

  var weatherLabel = weather.available === true && weather.tempC !== undefined
    ? String(weather.tempC) + '°C'
    : '--°C';
  var weatherIcon = (typeof weather.iconName === 'string' && weather.iconName)
    ? weather.iconName
    : 'cloud.sun.fill';

  var cpuPct = tel.cpu && tel.cpu.percent !== undefined ? Number(tel.cpu.percent) : 0;
  var ramPct = tel.memory && tel.memory.ramPercent !== undefined ? Number(tel.memory.ramPercent) : 0;
  var tempVal = tel.cpu && typeof tel.cpu.tempC === 'number' ? Math.round(tel.cpu.tempC) : null;
  var vitalsText = 'CPU ' + cpuPct + '%  RAM ' + ramPct + '%' +
    (tempVal !== null ? '  ' + tempVal + '°' : '');

  var mediaActive = media.available === true && media.title;
  var mediaTitle = mediaActive ? String(media.title) : '';
  if (mediaTitle.length > 18) mediaTitle = mediaTitle.slice(0, 18) + '...';
  var unread = Number(notif.unread || 0);

  var leadingItems = [
    ui.button({
      id: 'bento_dash_launcher_btn',
      icon: 'sparkles',
      padding: 5,
      radius: 10,
      bgRole: 'surface',
      onTap: 'window.toggle_launcher',
      tooltip: 'Application Launcher'
    }),
    ui.card(
      [ui.atom('bar.workspaces')],
      {
        id: 'bento_dash_ws_pill',
        bgRole: 'surface',
        radius: 11,
        padding: 3
      }
    )
  ];

  var centerItems = [
    ui.card(
      [
        ui.row(
          [
            ui.icon('clock', { fontSize: 12.5, colorRole: 'accent' }),
            ui.text(clockLabel, {
              id: 'bento_dash_bar_clock',
              fontSize: 12.5,
              fontWeight: 'semibold',
              tabularFigures: true,
              colorRole: 'primary'
            }),
            ui.divider({ width: 1, height: 12, opacity: 0.25 }),
            ui.icon(weatherIcon, { fontSize: 12.5, colorRole: 'accent' }),
            ui.text(weatherLabel, {
              id: 'bento_dash_bar_weather',
              fontSize: 12,
              fontWeight: 'medium',
              tabularFigures: true,
              colorRole: 'secondary'
            })
          ],
          { gap: 7, align: 'center' }
        )
      ],
      {
        id: 'bento_dash_center_pill',
        bgRole: 'surface',
        radius: 12,
        padding: 6,
        onTap: { id: 'surface.toggle', params: { surfaceId: 'bento_dash.dashboard' } },
        tooltip: 'Toggle Dashboard'
      }
    )
  ];

  var trailingItems = [];
  if (mediaActive) {
    trailingItems.push(
      ui.card(
        [
          ui.row(
            [
              ui.icon(media.playing ? 'pause.fill' : 'play.fill', {
                fontSize: 11,
                colorRole: 'accent'
              }),
              ui.text(mediaTitle, {
                id: 'bento_dash_bar_media',
                fontSize: 11.5,
                fontWeight: 'medium',
                maxLines: 1,
                colorRole: 'primary'
              })
            ],
            { gap: 5, align: 'center' }
          )
        ],
        {
          id: 'bento_dash_media_pill',
          bgRole: 'surface',
          radius: 11,
          padding: 5,
          onTap: 'media.play_pause',
          tooltip: 'Play / Pause Media'
        }
      )
    );
  }

  if (opts.showVitalsPill) {
    trailingItems.push(
      ui.card(
        [
          ui.row(
            [
              ui.icon('cpu', { fontSize: 11.5, colorRole: 'accent' }),
              ui.text(vitalsText, {
                id: 'bento_dash_vitals_text',
                fontSize: 11.5,
                fontWeight: 'medium',
                tabularFigures: true,
                colorRole: 'primary'
              })
            ],
            { gap: 5, align: 'center' }
          )
        ],
        {
          id: 'bento_dash_vitals_pill',
          bgRole: 'surface',
          radius: 11,
          padding: 5,
          onTap: { id: 'surface.toggle', params: { surfaceId: 'bento_dash.dashboard' } },
          tooltip: 'Open System Vitals'
        }
      )
    );
  }

  trailingItems.push(
    ui.atom('tray.fold_bar'),
    ui.card(
      [
        ui.row(
          [
            ui.atom('bar.status_wifi'),
            ui.atom('bar.status_bluetooth'),
            ui.atom('bar.status_volume'),
            ui.atom('bar.status_battery'),
            ui.atom('bar.status_keyboard')
          ],
          { gap: 4, align: 'center' }
        )
      ],
      {
        id: 'bento_dash_status_cluster',
        bgRole: 'surface',
        radius: 11,
        padding: 3
      }
    ),
    ui.button({
      id: 'bento_dash_notif_btn',
      icon: unread > 0 ? 'bell.fill' : 'bell',
      text: unread > 0 ? String(unread) : undefined,
      fontSize: 11,
      padding: 5,
      radius: 10,
      bgRole: unread > 0 ? 'accent' : 'surface',
      onTap: { id: 'surface.toggle', params: { surfaceId: 'bento_dash.notifications' } },
      tooltip: 'Notifications & Clipboard'
    })
  );

  var floating = opts.floatingBar;
  return ui.surface({
    id: 'bento_dash.topbar',
    slot: 'primaryBar',
    role: 'bar',
    layer: 'aboveWindows',
    outputs: { scope: 'all' },
    placement: {
      mode: 'edge',
      edge: 'top',
      order: 0,
      thickness: floating ? 40 : 36,
      lengthMode: 'full',
      insets: floating
        ? { top: 6, right: 12, bottom: 0, left: 12 }
        : { top: 0, right: 0, bottom: 0, left: 0 }
    },
    lifecycle: {
      reserveWorkArea: true,
      autoHide: 'never',
      hideOnFullscreen: true,
      showInOverview: true,
      showOnDesktop: true
    },
    chrome: {
      material: floating ? 'blur' : 'solid',
      cornerRadius: floating ? 14 : 0,
      padding: 4,
      edgeAttachment: floating ? 'none' : 'topEdge',
      motion: 'subtle'
    },
    root: ui.atom('bar.zone_layout', {
      direction: 'horizontal',
      spacing: 8,
      crossExtent: 28,
      leading: leadingItems,
      center: centerItems,
      trailing: trailingItems
    })
  });
}

exports.buildTopBarSurface = buildTopBarSurface;
