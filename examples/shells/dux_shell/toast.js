/// <reference path="../../../docs/script-sdk/denial-shell.d.ts" />
'use strict';

var T = require('./theme.js');

/**
 * Dux Global Toast Overlay (refs/topbar-refs/dux-shell/quickshell/Modules/Toast.qml).
 * Drops from the top edge below the bar with info / warning / error M3 styling.
 */
function showToast(message, level) {
  state.set('duxToast', {
    message: String(message || ''),
    level: String(level || 'info'),
    atMs: Date.now()
  });
}

function dismissToast() {
  state.set('duxToast', null);
}

function buildToastSurface(ctx, opts) {
  var P = T.resolveTheme(ctx, opts && opts.themeName);
  var toast = state.get('duxToast', null);
  var visible = !!(toast && toast.message && (Date.now() - Number(toast.atMs || 0) < 4200));
  var level = toast ? String(toast.level || 'info') : 'info';

  var bg = level === 'error'
    ? P.errorContainer
    : (level === 'warn' ? T.blend(P.surfaceContainerHigh, P.warning, 0.25) : T.withAlpha(P.surfaceContainerHigh, 0.96));
  var fg = level === 'error' ? P.error : (level === 'warn' ? P.warning : P.primary);
  var iconName = level === 'error'
    ? 'exclamationmark.triangle.fill'
    : (level === 'warn' ? 'exclamationmark.circle.fill' : 'checkmark.circle.fill');

  var rootNode = visible
    ? T.popoutShell([
        ui.row([
          ui.icon(iconName, { fontSize: 16, colorRole: fg }),
          ui.text(String(toast.message), {
            fontSize: 12.5,
            fontWeight: 'medium',
            colorRole: P.text,
            maxLines: 2,
            flex: 1
          }),
          ui.card([
            ui.icon('xmark', { fontSize: 11, colorRole: P.textMuted })
          ], {
            width: 24,
            height: 24,
            radius: 12,
            cornerRadii: [12, 12, 12, 12],
            padding: 0,
            align: 'center',
            bgRole: P.surfaceContainerHighest,
            atomOptions: { exactRadius: true, ripple: true, bleed: true },
            onTap: dismissToast
          })
        ], { gap: 10, align: 'center' })
      ], {
        id: 'dux_pack_toast_card',
        radius: 18,
        padding: 10,
        width: 340,
        bgRole: bg,
        borderColorRole: T.withAlpha(fg, 0.45),
        animate: { entrance: 'springDown', durationMs: 200, curve: 'fastSpatial' }
      }, P)
    : ui.spacer({ width: 1, height: 1 });

  return ui.surface({
    id: 'dux_shell.toast',
    role: 'osd',
    enabled: true,
    layer: 'aboveWindows',
    outputs: { scope: 'all' },
    placement: {
      mode: 'relative',
      xNorm: 0.5,
      yNorm: 0.0,
      pivotX: 0.5,
      pivotY: 0.0,
      offsetY: 50,
      width: 360,
      height: 64,
      insets: { top: 50, right: 12, bottom: 12, left: 12 }
    },
    lifecycle: {
      reserveWorkArea: false,
      clickThrough: !visible,
      dismissOnOutsideTap: false,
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
    root: rootNode
  });
}

module.exports = {
  showToast: showToast,
  dismissToast: dismissToast,
  buildToastSurface: buildToastSurface
};
