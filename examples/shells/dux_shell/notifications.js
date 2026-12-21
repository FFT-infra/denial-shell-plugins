/// <reference path="../../../docs/script-sdk/denial-shell.d.ts" />
'use strict';

var T = require('./theme.js');

function fmtRelTime(timeMs) {
  if (!timeMs) return '';
  var diff = Math.max(0, Math.floor((Date.now() - Number(timeMs)) / 1000));
  if (diff < 60) return '刚刚';
  if (diff < 3600) return Math.floor(diff / 60) + '分钟前';
  if (diff < 86400) return Math.floor(diff / 3600) + '小时前';
  return Math.floor(diff / 86400) + '天前';
}

/**
 * Dux NotificationCenter body (Modules/Notifications/Center/NotificationCenterPopout.qml
 * + DndPresets.qml). Used both standalone and embedded as Overview right column (w:3, h:5).
 */
function buildNotificationBody(bus, embedded, theme) {
  var P = theme || T.DUX_PALETTE;
  var notif = bus.notifications || {};
  var dnd = notif.dnd === true;
  var groups = Array.isArray(notif.groups) ? notif.groups : [];
  var showDndMenu = state.get('ncDndMenu', false) === true;
  var totalCount = Number(notif.totalCount || 0);

  var header = ui.row([
    ui.icon(dnd ? 'bell.slash' : 'bell', { fontSize: 16, colorRole: dnd ? P.textMuted : P.primary }),
    ui.text(totalCount > 0 ? ('通知 (' + totalCount + ')') : '通知', {
      fontSize: 14,
      fontWeight: 'semibold',
      colorRole: P.text,
      flex: 1
    }),
    ui.card([
      ui.row([
        ui.spacer({ width: 10, height: 1 }),
        ui.icon(dnd ? 'bell.slash' : 'moon', { fontSize: 11.5, colorRole: dnd ? P.onPrimary : P.textMuted }),
        ui.spacer({ width: 4, height: 1 }),
        ui.text(dnd ? '勿扰中' : '勿扰', { fontSize: 11, fontWeight: 'medium', colorRole: dnd ? P.onPrimary : P.text }),
        ui.spacer({ width: 10, height: 1 })
      ], { gap: 0, align: 'center' })
    ], {
      height: 28,
      radius: 14,
      cornerRadii: [14, 14, 14, 14],
      padding: 0,
      align: 'center',
      bgRole: dnd ? P.primary : P.surfaceContainerHigh,
      atomOptions: { exactRadius: true, ripple: true, bleed: true },
      onTap: function () { state.set('ncDndMenu', !showDndMenu); }
    }),
    groups.length > 0
      ? ui.card([
          ui.row([
            ui.spacer({ width: 10, height: 1 }),
            ui.text('清空', { fontSize: 11, fontWeight: 'medium', colorRole: P.textMuted }),
            ui.spacer({ width: 10, height: 1 })
          ], { gap: 0, align: 'center' })
        ], {
          height: 28,
          radius: 14,
          cornerRadii: [14, 14, 14, 14],
          padding: 0,
          align: 'center',
          bgRole: P.surfaceContainerHigh,
          atomOptions: { exactRadius: true, ripple: true, bleed: true },
          onTap: 'notifications.clear_all'
        })
      : null
  ], { gap: 6, align: 'center' });

  var dndStrip = showDndMenu
    ? T.bentoCard([
        ui.row([
          ui.button(dnd ? '关闭勿扰' : '开启勿扰', {
            flex: 1,
            fontSize: 11.5,
            padding: 6,
            radius: 12,
            bgRole: dnd ? P.errorContainer : P.primaryContainer,
            colorRole: dnd ? P.error : P.onPrimaryContainer,
            onTap: function () {
              actions.dispatch('notifications.toggle_dnd');
              state.set('ncDndMenu', false);
            }
          }),
          ui.button('收起', {
            fontSize: 11.5,
            padding: 6,
            radius: 12,
            bgRole: P.surfaceContainerHigh,
            colorRole: P.textMuted,
            onTap: function () { state.set('ncDndMenu', false); }
          })
        ], { gap: 6, align: 'center' })
      ], { radius: 14, padding: 8, bgRole: P.surfaceContainerLow }, P)
    : null;

  var cards = [];
  for (var g = 0; g < Math.min(8, groups.length); g++) {
    var grp = groups[g];
    var members = Array.isArray(grp.members) ? grp.members : [];
    for (var m = 0; m < Math.min(3, members.length); m++) {
      var item = members[m];
      var actionRow = Array.isArray(item.actions) && item.actions.length > 0
        ? ui.row(
            item.actions.slice(0, 3).map(function (a) {
              return ui.button(String(a.label || a.key), {
                fontSize: 11,
                padding: 5,
                radius: 10,
                bgRole: P.secondaryContainer,
                colorRole: P.onSecondaryContainer,
                onTap: { id: 'notifications.invoke_action', params: { notificationId: item.id, actionKey: a.key } }
              });
            }),
            { gap: 6, align: 'start' }
          )
        : null;
      cards.push(
        T.bentoCard([
          ui.row([
            ui.text(String(item.appName || grp.appName || 'System'), { fontSize: 11, fontWeight: 'semibold', colorRole: P.primary, flex: 1 }),
            ui.text(fmtRelTime(item.timeMs), { fontSize: 10.5, colorRole: P.textMuted }),
            ui.button({
              icon: 'xmark',
              padding: 3,
              radius: 8,
              bgRole: P.surfaceContainerHighest,
              colorRole: P.textMuted,
              onTap: { id: 'notifications.dismiss', params: { id: item.id } }
            })
          ], { gap: 6, align: 'center' }),
          ui.text(String(item.summary || ''), { fontSize: 12.5, fontWeight: 'semibold', colorRole: P.text, maxLines: 2 }),
          item.body
            ? ui.text(String(item.body), { fontSize: 11.5, colorRole: P.textMuted, maxLines: 3 })
            : null,
          actionRow
        ], {
          id: 'dux_pack_notif_' + item.id,
          radius: 14,
          padding: 10,
          gap: 4,
          bgRole: P.surfaceContainerHigh,
          onSwipeLeft: { id: 'notifications.dismiss', params: { id: item.id } }
        }, P)
      );
    }
  }

  var listNode = cards.length > 0
    ? ui.scroll(cards, { gap: 7, maxHeight: embedded ? 380 : 460, align: 'stretch' })
    : ui.column([
        ui.spacer({ height: embedded ? 96 : 44 }),
        ui.card([
          ui.icon(dnd ? 'bell.slash' : 'bell', { fontSize: 22, colorRole: P.textMuted })
        ], {
          width: 48,
          height: 48,
          radius: 24,
          cornerRadii: [24, 24, 24, 24],
          padding: 0,
          align: 'center',
          bgRole: P.surfaceContainerHigh,
          atomOptions: { exactRadius: true, bleed: true }
        }),
        ui.text(dnd ? '勿扰模式已开启' : '暂无通知', { fontSize: 13, fontWeight: 'medium', colorRole: P.text }),
        ui.text(dnd ? '新通知将静默收集到此处' : '所有通知都已处理完毕', { fontSize: 11.5, colorRole: P.textMuted }),
        ui.spacer({ height: embedded ? 96 : 44 })
      ], { gap: 8, align: 'center' });

  return ui.column([header, dndStrip, listNode], { gap: 10, align: 'stretch' });
}

function buildNotificationsSurface(ctx, opts) {
  var P = T.resolveTheme(ctx, opts && opts.themeName);
  var bus = ctx.busData || {};
  return ui.surface({
    id: 'dux_shell.notifications',
    slot: 'notificationPanel',
    role: 'panel',
    enabled: true,
    layer: 'overlay',
    outputs: { scope: 'active' },
    placement: {
      mode: 'anchor',
      anchor: 'topTrailing',
      width: 400,
      maxHeight: 600,
      insets: { top: 6, right: 8, bottom: 14, left: 12 }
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
      buildNotificationBody(bus, false, P)
    ], {
      id: 'dux_pack_nc_shell',
      radius: 24,
      padding: 14,
      animate: { entrance: 'springPop', durationMs: 200, curve: 'defaultSpatial' }
    }, P)
  });
}

module.exports = {
  buildNotificationBody: buildNotificationBody,
  buildNotificationsSurface: buildNotificationsSurface
};
