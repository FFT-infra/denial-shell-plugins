/// <reference path="../../../docs/script-sdk/denial-shell.d.ts" />
'use strict';

var T = require('./theme.js');

var DEFAULT_APPS = [
  { appId: 'kitty', name: 'Kitty 终端', category: 'dev' },
  { appId: 'org.kde.dolphin', name: 'Dolphin 文件', category: 'system' },
  { appId: 'firefox', name: 'Firefox', category: 'net' },
  { appId: 'chromium', name: 'Chromium', category: 'net' },
  { appId: 'code', name: 'VS Code', category: 'dev' },
  { appId: 'org.gnome.Nautilus', name: '文件管理', category: 'system' },
  { appId: 'mpv', name: 'MPV 播放器', category: 'media' },
  { appId: 'org.kde.okular', name: 'Okular 文档', category: 'system' },
  { appId: 'com.obsproject.Studio', name: 'OBS Studio', category: 'media' },
  { appId: 'org.telegram.desktop', name: 'Telegram', category: 'net' }
];

var CATEGORIES = [
  { id: 'all', label: '全部' },
  { id: 'running', label: '运行中' },
  { id: 'dev', label: '开发' },
  { id: 'net', label: '网络' },
  { id: 'media', label: '媒体' },
  { id: 'system', label: '系统' }
];

/**
 * Dux AppDrawerPopout (refs/topbar-refs/dux-shell/quickshell/Modules/AppDrawer/AppDrawerPopout.qml):
 * 560x580 M3 Expressive top-leading drawer with search field, category filter chips,
 * Grid / List switcher, real app.icon rendering, running windows section, and 1-click
 * handoff to full system Omni Launcher.
 */
function buildAppDrawerSurface(ctx, opts) {
  var P = T.resolveTheme(ctx, opts && opts.themeName);
  var bus = ctx.busData || {};
  var wins = bus.windows || {};
  var runningItems = Array.isArray(wins.items) ? wins.items : [];
  var query = String(state.get('drawerQuery', '') || '').trim().toLowerCase();
  var cat = String(state.get('drawerCat', 'all') || 'all');
  var viewMode = String(storage.get('drawerViewMode', 'grid') || 'grid');

  // Merge live running apps + built-in catalog without duplicates
  var catalog = [];
  var seen = {};
  for (var r = 0; r < runningItems.length; r++) {
    var w = runningItems[r];
    if (!w || !w.appId) continue;
    var key = String(w.appId).toLowerCase();
    if (!seen[key]) {
      seen[key] = true;
      catalog.push({
        appId: String(w.appId),
        name: String(w.appName || w.appId),
        category: 'running',
        running: true,
        winId: w.id
      });
    }
  }
  for (var i = 0; i < DEFAULT_APPS.length; i++) {
    var a = DEFAULT_APPS[i];
    if (!seen[a.appId.toLowerCase()]) {
      seen[a.appId.toLowerCase()] = true;
      catalog.push(Object.assign({ running: false }, a));
    }
  }

  var filtered = catalog.filter(function (app) {
    if (cat === 'running' && !app.running) return false;
    if (cat !== 'all' && cat !== 'running' && app.category !== cat) return false;
    if (query && app.name.toLowerCase().indexOf(query) < 0 && app.appId.toLowerCase().indexOf(query) < 0) return false;
    return true;
  });

  var catRow = ui.row(
    CATEGORIES.map(function (c) {
      var sel = cat === c.id;
      return ui.card([
        ui.row([
          ui.spacer({ width: 10, height: 1 }),
          ui.text(c.label, { fontSize: 11.5, fontWeight: sel ? 'semibold' : 'medium', colorRole: sel ? P.onSecondaryContainer : P.textMuted }),
          ui.spacer({ width: 10, height: 1 })
        ], { gap: 0, align: 'center' })
      ], {
        height: 28, radius: 14, cornerRadii: [14, 14, 14, 14], padding: 0, align: 'center',
        bgRole: sel ? P.secondaryContainer : P.surfaceContainerHigh, borderWidth: 0,
        atomOptions: { exactRadius: true, ripple: true, bleed: true },
        onTap: function () { state.set('drawerCat', c.id); }
      });
    }),
    { gap: 6, align: 'center' }
  );

  var contentNode;
  if (filtered.length === 0) {
    contentNode = T.bentoCard([
      ui.column([
        ui.text('未找到匹配应用', { fontSize: 13, fontWeight: 'medium', colorRole: P.text }),
        ui.button('打开全局应用搜索 (Omni)', {
          fontSize: 12, padding: 8, radius: 12, bgRole: P.primary, colorRole: P.onPrimary,
          onTap: 'window.toggle_launcher'
        })
      ], { gap: 10, align: 'center' })
    ], { radius: 18, padding: 24, bgRole: P.surfaceContainer }, P);
  } else if (viewMode === 'list') {
    contentNode = ui.scroll(
      filtered.map(function (app) {
        return T.bentoCard([
          ui.row([
            ui.atom('app.icon', { appId: app.appId, size: 28 }),
            ui.column([
              ui.text(app.name, { fontSize: 13, fontWeight: 'semibold', colorRole: P.text, maxLines: 1 }),
              ui.text(app.running ? '运行中  点击聚焦' : app.appId, { fontSize: 11, colorRole: app.running ? P.primary : P.textMuted, maxLines: 1 })
            ], { gap: 1, align: 'start', flex: 1 }),
            ui.icon('chevron.right', { fontSize: 12, colorRole: P.textMuted })
          ], { gap: 10, align: 'center' })
        ], {
          radius: 14, padding: 10, bgRole: P.surfaceContainerHigh,
          onTap: app.running
            ? { id: 'window.focus', params: { id: app.winId } }
            : { id: 'window.launch_app', params: { appId: app.appId } }
        }, P);
      }),
      { gap: 6, maxHeight: 370, align: 'stretch' }
    );
  } else {
    // 4-column M3 launcher tile grid (Theme.launcherTileSize)
    var gridRows = [];
    for (var g = 0; g < filtered.length; g += 4) {
      var rowKids = [];
      for (var c = 0; c < 4; c++) {
        var item = filtered[g + c];
        if (!item) {
          rowKids.push(ui.spacer(1));
        } else {
          (function (app) {
            rowKids.push(
              T.bentoCard([
                ui.column([
                  ui.atom('app.icon', { appId: app.appId, size: 42 }),
                  ui.text(T.trunc(app.name, 10), { fontSize: 11.5, fontWeight: 'medium', colorRole: P.text, maxLines: 1 }),
                  app.running
                    ? ui.card([], { width: 14, height: 3, radius: 1.5, cornerRadii: [1.5, 1.5, 1.5, 1.5], padding: 0, bgRole: P.primary, atomOptions: { exactRadius: true, bleed: true } })
                    : null
                ], { gap: 6, align: 'center' })
              ], {
                flex: 1, height: 96, radius: 18, padding: 10, align: 'center',
                bgRole: P.surfaceContainerHigh,
                onTap: app.running
                  ? { id: 'window.focus', params: { id: app.winId } }
                  : { id: 'window.launch_app', params: { appId: app.appId } }
              }, P)
            );
          })(item);
        }
      }
      gridRows.push(ui.row(rowKids, { gap: 8, align: 'center' }));
    }
    contentNode = ui.scroll(gridRows, { gap: 8, maxHeight: 380, align: 'stretch' });
  }

  return ui.surface({
    id: 'dux_shell.app_drawer',
    role: 'panel',
    enabled: true,
    layer: 'overlay',
    outputs: { scope: 'active' },
    placement: { mode: 'anchor', anchor: 'topLeading', width: 540, maxHeight: 580, insets: { top: 6, right: 12, bottom: 12, left: 8 } },
    lifecycle: { reserveWorkArea: false, dismissOnOutsideTap: true, hideOnFullscreen: true },
    chrome: { material: 'frameless', cornerRadius: 24, padding: 0, motion: 'subtle' },
    config: { exclusiveGroup: 'primary' },
    root: T.popoutShell([
      ui.row([
        ui.input({
          id: 'dux_drawer_search',
          placeholder: '搜索应用或输入名称…',
          value: query,
          flex: 1,
          onChanged: function (p) { state.set('drawerQuery', String((p && p.value) || '')); }
        }),
        ui.card([
          ui.icon(viewMode === 'grid' ? 'list.bullet' : 'square.grid.2x2', { fontSize: 15, colorRole: P.text })
        ], {
          width: 36, height: 36, radius: 18, cornerRadii: [18, 18, 18, 18], padding: 0, align: 'center',
          bgRole: P.surfaceContainerHigh, borderWidth: 0,
          atomOptions: { exactRadius: true, ripple: true, bleed: true },
          onTap: function () { storage.set('drawerViewMode', viewMode === 'grid' ? 'list' : 'grid'); }
        }),
        ui.button('全部应用', {
          fontSize: 11.5, padding: 7, radius: 12, bgRole: P.primaryContainer, colorRole: P.onPrimaryContainer,
          onTap: 'window.toggle_launcher'
        })
      ], { gap: 8, align: 'center' }),
      catRow,
      contentNode
    ], {
      id: 'dux_app_drawer_shell',
      radius: 24,
      padding: 14,
      gap: 10,
      animate: { entrance: 'springPop', durationMs: 200, curve: 'defaultSpatial' }
    }, P)
  });
}

module.exports = {
  buildAppDrawerSurface: buildAppDrawerSurface
};
