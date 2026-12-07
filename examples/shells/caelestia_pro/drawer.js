/// <reference path="../../../docs/script-sdk/denial-shell.d.ts" />
'use strict';

/**
 * Builds the left-anchored slide-out tabbed drawer (`anchor: 'leftCenter'`,
 * `width: 400`, dark HCT surface, `acceptExtensionDashTabs: true`) with
 * Dashboard, Media & Lyrics, and System & Agenda tabs.
 */
function buildLyricsCard(lyrics, media) {
  var current = lyrics.available && lyrics.current
    ? String(lyrics.current)
    : (media.playing ? 'Syncing live LRC lyrics' : 'Play media to view synced lyrics');
  var prev = lyrics.available && lyrics.prev ? String(lyrics.prev) : '';
  var next = lyrics.available && lyrics.next ? String(lyrics.next) : '';

  return ui.card(
    [
      ui.row(
        [
          ui.icon('sparkles', { fontSize: 13, colorRole: 'accent' }),
          ui.text('Synced Lyrics', {
            zhText: '实时歌词',
            fontSize: 12,
            fontWeight: 'semibold',
            colorRole: 'primary'
          })
        ],
        { gap: 6, align: 'center' }
      ),
      prev
        ? ui.text(prev, { fontSize: 11, maxLines: 1, colorRole: 'secondary', opacity: 0.7 })
        : null,
      ui.text(current, {
        id: 'caelestia_lyric_now',
        fontSize: 13.5,
        fontWeight: 'bold',
        maxLines: 2,
        colorRole: 'primary'
      }),
      next
        ? ui.text(next, { fontSize: 11.5, maxLines: 1, colorRole: 'secondary' })
        : null
    ],
    {
      id: 'caelestia_lyrics_card',
      bgRole: 'surface',
      radius: 16,
      padding: 12,
      gap: 4,
      align: 'stretch'
    }
  );
}

function buildAgendaListCard(cal) {
  var events = Array.isArray(cal.todayEvents) && cal.todayEvents.length > 0
    ? cal.todayEvents.slice(0, 4)
    : (cal.nextEvent ? [cal.nextEvent] : []);

  var rows = events.length > 0
    ? events.map(function (ev, idx) {
        return ui.row(
          [
            ui.text(String(ev.timeLabel || 'All day'), {
              id: 'caelestia_ev_time_' + idx,
              fontSize: 11,
              fontWeight: 'semibold',
              tabularFigures: true,
              colorRole: 'accent'
            }),
            ui.text(String(ev.title || 'Event'), {
              id: 'caelestia_ev_title_' + idx,
              fontSize: 12,
              maxLines: 1,
              colorRole: 'primary',
              flex: 1
            })
          ],
          { gap: 8, align: 'center' }
        );
      })
    : [
        ui.text('No scheduled ICS events today', {
          zhText: '今日暂无本地 ICS 日程',
          fontSize: 11.5,
          colorRole: 'secondary'
        })
      ];

  return ui.card(
    [
      ui.row(
        [
          ui.icon('calendar', { fontSize: 13, colorRole: 'accent' }),
          ui.text('Agenda', {
            zhText: '今日日程',
            fontSize: 12,
            fontWeight: 'semibold',
            colorRole: 'primary'
          })
        ],
        { gap: 6, align: 'center' }
      ),
      ui.column(rows, { gap: 5, align: 'stretch' })
    ],
    {
      id: 'caelestia_agenda_card',
      bgRole: 'surface',
      radius: 16,
      padding: 10,
      gap: 8,
      align: 'stretch'
    }
  );
}

function buildDrawerSurface(ctx) {
  var media = (ctx.busData && ctx.busData.media) || {};
  var lyrics = (ctx.busData && ctx.busData.lyrics) || {};
  var cal = (ctx.busData && ctx.busData.calendar) || {};

  return ui.surface({
    id: 'caelestia_pro.drawer',
    slot: 'primaryPanel',
    role: 'drawer',
    layer: 'overlay',
    outputs: { scope: 'active' },
    placement: {
      mode: 'anchor',
      anchor: 'leftCenter',
      width: 400,
      maxHeight: 680,
      insets: { top: 18, right: 16, bottom: 18, left: 6 }
    },
    lifecycle: {
      dismissOnOutsideTap: true
    },
    chrome: {
      material: 'solid',
      cornerRadius: 20,
      padding: 16,
      edgeAttachment: 'leftEdge',
      motion: 'edgeSlide'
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
            ui.column(
              [
                ui.grid(
                  [
                    ui.atom('wifi.toggle', { style: 'pill' }),
                    ui.atom('bluetooth.toggle', { style: 'pill' }),
                    ui.atom('focus.toggle', { style: 'pill' }),
                    ui.atom('nightlight.toggle', { style: 'pill' }),
                    ui.atom('caffeine.toggle', { style: 'pill' }),
                    ui.atom('powermode.toggle', { style: 'pill' })
                  ],
                  { id: 'caelestia_pro_toggles', columns: 2, gap: 8 }
                ),
                ui.card(
                  [
                    ui.atom('audio.slider'),
                    ui.atom('display.slider')
                  ],
                  {
                    id: 'caelestia_pro_sliders',
                    bgRole: 'surface',
                    radius: 16,
                    padding: 10,
                    gap: 8,
                    align: 'stretch'
                  }
                ),
                ui.atom('vitals.strip')
              ],
              {
                id: 'caelestia_pro_tab_dash',
                text: 'Dashboard',
                zhText: '仪表盘',
                gap: 10,
                align: 'stretch'
              }
            ),
            ui.column(
              [
                ui.card(
                  [
                    ui.atom('media.player'),
                    ui.atom('media.spectrum_bars')
                  ],
                  {
                    id: 'caelestia_pro_media_card',
                    bgRole: 'surface',
                    radius: 16,
                    padding: 10,
                    gap: 8,
                    align: 'stretch'
                  }
                ),
                buildLyricsCard(lyrics, media),
                ui.atom('weather.summary')
              ],
              {
                id: 'caelestia_pro_tab_media',
                text: 'Media & Lyrics',
                zhText: '媒体与歌词',
                gap: 10,
                align: 'stretch'
              }
            ),
            ui.column(
              [
                ui.card(
                  [ui.atom('calendar.month')],
                  {
                    id: 'caelestia_pro_cal_card',
                    bgRole: 'surface',
                    radius: 16,
                    padding: 10,
                    align: 'stretch'
                  }
                ),
                buildAgendaListCard(cal),
                ui.atom('vitals.monitor')
              ],
              {
                id: 'caelestia_pro_tab_sys',
                text: 'System & Agenda',
                zhText: '系统与日程',
                gap: 10,
                align: 'stretch'
              }
            )
          ],
          {
            id: 'caelestia_pro_tabs',
            valueExpr: 'state.caelestia_pro_tab',
            atomOptions: { acceptExtensionDashTabs: true }
          }
        )
      ],
      { id: 'caelestia_pro_drawer_root', gap: 12, align: 'stretch' }
    )
  });
}

exports.buildDrawerSurface = buildDrawerSurface;
