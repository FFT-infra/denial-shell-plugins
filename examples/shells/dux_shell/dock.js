/// <reference path="../../../docs/script-sdk/denial-shell.d.ts" />
'use strict';

var T = require('./theme.js');

/**
 * Dux Floating Bottom Dock (refs/topbar-refs/dux-shell/quickshell/Modules/Dock/Dock.qml
 * + DockBody.qml + DockAppButton.qml + DockGeometry.qml).
 * Renders a centered M3 pill dock with launcher button, running apps with active
 * primary indicator pills, and quick dashboard / settings buttons.
 */
function buildDockSurface(ctx, opts) {
  var P = T.resolveTheme(ctx, opts && opts.themeName);
  var bus = ctx.busData || {};
  var wins = bus.windows || {};
  var items = Array.isArray(wins.items) ? wins.items : (Array.isArray(wins.list) ? wins.list : []);

  // Deduplicate running apps by appId while keeping focused state & window id
  var seen = {};
  var apps = [];
  for (var i = 0; i < items.length; i++) {
    var w = items[i];
    if (!w) continue;
    var aid = String(w.appId || w.appName || ('win_' + w.id)).trim();
    if (!seen[aid]) {
      seen[aid] = {
        appId: String(w.appId || ''),
        name: String(w.appName || w.appId || w.title || 'App'),
        winId: w.id,
        focused: w.active === true || w.focused === true,
        count: 1
      };
      apps.push(seen[aid]);
    } else {
      seen[aid].count += 1;
      if (w.active === true || w.focused === true) {
        seen[aid].focused = true;
        seen[aid].winId = w.id;
      }
    }
  }

  var dockNodes = [
    // Launcher button (DockLauncherButton.qml)
    ui.card([
      T.distroEmblem(22, P.onPrimaryContainer)
    ], {
      id: 'dux_dock_launcher',
      width: 44,
      height: 44,
      radius: 16,
      cornerRadii: [16, 16, 16, 16],
      padding: 0,
      align: 'center',
      bgRole: P.primaryContainer,
      stateStyles: T.tileStates(P, false),
      atomOptions: { exactRadius: true, ripple: true, bleed: true },
      onTap: 'window.toggle_launcher'
    })
  ];

  if (apps.length > 0) {
    dockNodes.push(
      ui.card([], {
        width: 1,
        height: 28,
        radius: 1,
        cornerRadii: [1, 1, 1, 1],
        padding: 0,
        bgRole: P.outlineLight,
        atomOptions: { exactRadius: true, bleed: true }
      })
    );
  }

  for (var a = 0; a < Math.min(10, apps.length); a++) {
    (function (app) {
      dockNodes.push(
        ui.card([
          ui.column([
            ui.atom('app.icon', { appId: app.appId, size: 30 }),
            ui.card([], {
              width: app.focused ? 16 : 6,
              height: 3,
              radius: 1.5,
              cornerRadii: [1.5, 1.5, 1.5, 1.5],
              padding: 0,
              bgRole: app.focused ? P.primary : T.withAlpha(P.textMuted, 0.55),
              animate: { durationMs: 180, curve: 'fastSpatial' },
              atomOptions: { exactRadius: true, bleed: true }
            })
          ], { gap: 3, align: 'center' })
        ], {
          id: 'dux_dock_app_' + app.winId,
          width: 46,
          height: 46,
          radius: 14,
          cornerRadii: [14, 14, 14, 14],
          padding: 0,
          align: 'center',
          bgRole: app.focused ? P.surfaceContainerHighest : 'none',
          stateStyles: T.tileStates(P, false),
          atomOptions: { exactRadius: true, ripple: true, bleed: true },
          onTap: { id: 'window.focus', params: { id: app.winId } }
        })
      );
    })(apps[a]);
  }

  dockNodes.push(
    ui.card([], {
      width: 1,
      height: 28,
      radius: 1,
      cornerRadii: [1, 1, 1, 1],
      padding: 0,
      bgRole: P.outlineLight,
      atomOptions: { exactRadius: true, bleed: true }
    }),
    ui.card([
      ui.icon('square.grid.2x2', { fontSize: 18, colorRole: P.text })
    ], {
      id: 'dux_dock_dash',
      width: 44,
      height: 44,
      radius: 14,
      cornerRadii: [14, 14, 14, 14],
      padding: 0,
      align: 'center',
      bgRole: P.surfaceContainerHigh,
      stateStyles: T.tileStates(P, false),
      atomOptions: { exactRadius: true, ripple: true, bleed: true },
      onTap: { id: 'surface.toggle', params: { surfaceId: 'dux_shell.dash' } }
    }),
    ui.card([
      ui.icon('gear', { fontSize: 18, colorRole: P.text })
    ], {
      id: 'dux_dock_settings',
      width: 44,
      height: 44,
      radius: 14,
      cornerRadii: [14, 14, 14, 14],
      padding: 0,
      align: 'center',
      bgRole: P.surfaceContainerHigh,
      stateStyles: T.tileStates(P, false),
      atomOptions: { exactRadius: true, ripple: true, bleed: true },
      onTap: { id: 'dialog.open', params: { kind: 'settings' } }
    })
  );

  return ui.surface({
    id: 'dux_shell.dock',
    slot: 'primaryDock',
    role: 'dock',
    enabled: true,
    layer: 'aboveWindows',
    outputs: { scope: 'all' },
    placement: {
      mode: 'edge',
      edge: 'bottom',
      order: 0,
      thickness: 68,
      lengthMode: 'content',
      align: 'center'
    },
    lifecycle: {
      reserveWorkArea: false,
      autoHide: 'smart',
      hideOnFullscreen: true,
      showInOverview: true,
      showOnDesktop: true
    },
    chrome: {
      material: 'frameless',
      cornerRadius: 0,
      padding: 0,
      motion: 'springPop'
    },
    root: ui.column([
      T.popoutShell([
        ui.row(dockNodes, { gap: 6, align: 'center' })
      ], {
        id: 'dux_dock_body',
        radius: 22,
        padding: 7,
        bgRole: T.withAlpha(P.surfaceContainer, 0.94),
        borderColorRole: P.outlineLight
      }, P),
      ui.spacer({ height: 6 })
    ], { gap: 0, align: 'center' })
  });
}

module.exports = {
  buildDockSurface: buildDockSurface
};
