/// <reference path="../../../docs/script-sdk/denial-shell.d.ts" />
'use strict';

/**
 * Builds the 46px left vertical rail (`edge: 'left'`) with top launcher glyph,
 * vertical pill workspaces, centered vertical stacked clock (`HH` over `mm`),
 * bottom vertical status icons, and power button.
 */
function buildVerticalWorkspacePills(workspaces) {
  var items = Array.isArray(workspaces.items) && workspaces.items.length > 0
    ? workspaces.items.slice(0, 6)
    : [
        { id: 1, active: true, occupied: true },
        { id: 2, active: false, occupied: false },
        { id: 3, active: false, occupied: false },
        { id: 4, active: false, occupied: false }
      ];

  var pills = items.map(function (ws) {
    var active = ws.active === true;
    var occupied = ws.occupied === true;
    return ui.card(
      [
        ui.text(String(ws.id), {
          fontSize: active ? 11 : 10,
          fontWeight: active ? 'bold' : 'medium',
          colorRole: active ? 'primary' : 'secondary'
        })
      ],
      {
        id: 'caelestia_ws_' + ws.id,
        width: 24,
        height: active ? 28 : 18,
        radius: 12,
        padding: 2,
        align: 'center',
        bgRole: active ? 'accent' : (occupied ? 'surface' : 'transparent'),
        opacity: active ? 1.0 : (occupied ? 0.85 : 0.45),
        onTap: { id: 'workspace.switch', params: { workspaceId: ws.id } },
        tooltip: 'Workspace ' + ws.id
      }
    );
  });

  return ui.card(
    [ui.column(pills, { gap: 5, align: 'center' })],
    {
      id: 'caelestia_ws_capsule',
      bgRole: 'surface',
      radius: 14,
      padding: 4,
      align: 'center'
    }
  );
}

function buildLeftRailSurface(ctx) {
  var time = (ctx.busData && ctx.busData.time) || {};
  var workspaces = (ctx.busData && ctx.busData.workspaces) || {};
  var battery = (ctx.busData && ctx.busData.battery) || {};
  var hhmm = String(time.hhmm || '00:00');
  var parts = hhmm.split(':');
  var hh = parts[0] || '00';
  var mm = parts[1] || '00';
  var batPct = battery.percent !== undefined ? Math.round(Number(battery.percent)) : 100;
  var batPresent = battery.present !== false;

  return ui.surface({
    id: 'caelestia_pro.rail',
    slot: 'primaryBar',
    role: 'bar',
    layer: 'aboveWindows',
    outputs: { scope: 'all' },
    placement: {
      mode: 'edge',
      edge: 'left',
      order: 0,
      thickness: 46,
      lengthMode: 'full',
      insets: { top: 0, right: 0, bottom: 0, left: 0 }
    },
    lifecycle: {
      reserveWorkArea: true,
      autoHide: 'never',
      hideOnFullscreen: true,
      showInOverview: true,
      showOnDesktop: true
    },
    chrome: {
      material: 'solid',
      cornerRadius: 0,
      padding: 4,
      edgeAttachment: 'leftEdge',
      motion: 'subtle'
    },
    root: ui.column(
      [
        ui.spacer({ height: 18 }),
        ui.button({
          id: 'caelestia_rail_launcher',
          icon: 'sparkles',
          padding: 6,
          radius: 12,
          bgRole: 'accent',
          onTap: 'window.toggle_launcher',
          tooltip: 'Launcher'
        }),
        ui.button({
          id: 'caelestia_rail_drawer',
          icon: 'square.grid.2x2',
          padding: 6,
          radius: 11,
          bgRole: 'surface',
          onTap: { id: 'surface.toggle', params: { surfaceId: 'caelestia_pro.drawer' } },
          tooltip: 'Toggle Caelestia Drawer'
        }),
        buildVerticalWorkspacePills(workspaces),
        ui.spacer(1),
        ui.card(
          [
            ui.column(
              [
                ui.text(hh, {
                  id: 'caelestia_clock_hh',
                  fontSize: 15,
                  fontWeight: 'bold',
                  tabularFigures: true,
                  colorRole: 'primary'
                }),
                ui.text(mm, {
                  id: 'caelestia_clock_mm',
                  fontSize: 14,
                  fontWeight: 'medium',
                  tabularFigures: true,
                  colorRole: 'accent'
                })
              ],
              { gap: 1, align: 'center' }
            )
          ],
          {
            id: 'caelestia_clock_pill',
            bgRole: 'surface',
            radius: 12,
            padding: 5,
            onTap: { id: 'surface.toggle', params: { surfaceId: 'caelestia_pro.drawer' } },
            tooltip: 'Open Dashboard Drawer'
          }
        ),
        ui.spacer(1),
        ui.card(
          [
            ui.column(
              [
                ui.atom('bar.status_wifi'),
                ui.atom('bar.status_bluetooth'),
                ui.atom('bar.status_volume'),
                batPresent
                  ? ui.column(
                      [
                        ui.icon('battery.full', { fontSize: 12, colorRole: 'accent' }),
                        ui.text(batPct + '%', {
                          id: 'caelestia_rail_bat_pct',
                          fontSize: 9.5,
                          fontWeight: 'semibold',
                          tabularFigures: true,
                          colorRole: 'primary'
                        })
                      ],
                      { gap: 1, align: 'center' }
                    )
                  : null
              ],
              { gap: 6, align: 'center' }
            )
          ],
          {
            id: 'caelestia_status_stack',
            bgRole: 'surface',
            radius: 14,
            padding: 5,
            align: 'center'
          }
        ),
        ui.button({
          id: 'caelestia_rail_power',
          icon: 'power.circle',
          padding: 6,
          radius: 12,
          colorRole: 'danger',
          bgRole: 'surface',
          onTap: { id: 'dialog.open', params: { kind: 'power' } },
          tooltip: 'Power Menu'
        }),
        ui.spacer({ height: 18 })
      ],
      { id: 'caelestia_rail_col', gap: 8, align: 'center' }
    )
  });
}

exports.buildLeftRailSurface = buildLeftRailSurface;
