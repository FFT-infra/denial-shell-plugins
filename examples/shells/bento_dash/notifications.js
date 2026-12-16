/// <reference path="../../../docs/script-sdk/denial-shell.d.ts" />
'use strict';

/**
 * Builds the Bento Dash dedicated Notifications & Clipboard drawer (`secondaryPanel`).
 */
function buildNotificationsSurface() {
  return ui.surface({
    id: 'bento_dash.notifications',
    slot: 'secondaryPanel',
    role: 'panel',
    layer: 'overlay',
    outputs: { scope: 'active' },
    placement: {
      mode: 'anchor',
      anchor: 'topTrailing',
      width: 404,
      maxHeight: 620,
      insets: { top: 8, right: 14, bottom: 16, left: 16 }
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
      exclusiveGroup: 'primary'
    },
    root: ui.tabs(
      [
        ui.column(
          [
            ui.atom('nc.header'),
            ui.atom('nc.notifications_stack'),
            ui.atom('nc.footer')
          ],
          {
            id: 'bento_dash_drawer_notif',
            text: 'Notifications',
            zhText: '通知',
            gap: 10,
            align: 'stretch'
          }
        ),
        ui.column(
          [ui.atom('clipboard.feed')],
          {
            id: 'bento_dash_drawer_clip',
            text: 'Clipboard',
            zhText: '剪贴板',
            gap: 10,
            align: 'stretch'
          }
        )
      ],
      {
        id: 'bento_dash_drawer_tabs',
        valueExpr: 'state.bento_dash_drawer_tab'
      }
    )
  });
}

exports.buildNotificationsSurface = buildNotificationsSurface;
