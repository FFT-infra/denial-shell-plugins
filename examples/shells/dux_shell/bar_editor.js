/// <reference path="../../../docs/script-sdk/denial-shell.d.ts" />
'use strict';

var T = require('./theme.js');

var DEFAULT_BAR_LAYOUT = {
  left: ['launcherButton', 'workspaceSwitcher', 'focusedWindow'],
  center: ['music', 'clock', 'weather'],
  right: ['systemTray', 'clipboard', 'cpuUsage', 'memUsage', 'notificationButton', 'battery', 'controlCenterButton']
};

var WIDGET_META = {
  launcherButton: { label: '启动器', icon: 'square.grid.2x2' },
  workspaceSwitcher: { label: '工作区', icon: 'rectangle.stack' },
  focusedWindow: { label: '焦点窗口', icon: 'macwindow' },
  music: { label: '媒体胶囊', icon: 'media' },
  clock: { label: '时钟日期', icon: 'clock' },
  weather: { label: '实时天气', icon: 'sun.max.fill' },
  notepad: { label: '快捷便签', icon: 'doc' },
  systemTray: { label: '系统托盘', icon: 'square.grid.2x2' },
  clipboard: { label: '剪贴板', icon: 'clipboard' },
  cpuUsage: { label: 'CPU 占用', icon: 'cpu' },
  memUsage: { label: '内存占用', icon: 'memory' },
  notificationButton: { label: '通知铃铛', icon: 'bell' },
  battery: { label: '电池槽', icon: 'battery.75' },
  controlCenterButton: { label: '控制中心', icon: 'slider.horizontal.3' },
  powerMenuButton: { label: '电源按钮', icon: 'power.circle' }
};

var ALL_WIDGET_IDS = Object.keys(WIDGET_META);

function getBarLayout() {
  var saved = storage.get('barLayout', null);
  if (saved && Array.isArray(saved.left) && Array.isArray(saved.center) && Array.isArray(saved.right)) {
    return {
      left: saved.left.slice(),
      center: saved.center.slice(),
      right: saved.right.slice()
    };
  }
  return {
    left: DEFAULT_BAR_LAYOUT.left.slice(),
    center: DEFAULT_BAR_LAYOUT.center.slice(),
    right: DEFAULT_BAR_LAYOUT.right.slice()
  };
}

function saveBarLayout(layout) {
  storage.set('barLayout', layout);
}

function resetBarLayout() {
  storage.set('barLayout', {
    left: DEFAULT_BAR_LAYOUT.left.slice(),
    center: DEFAULT_BAR_LAYOUT.center.slice(),
    right: DEFAULT_BAR_LAYOUT.right.slice()
  });
}

function moveWithinZone(zone, idx, delta) {
  var layout = getBarLayout();
  var list = layout[zone];
  var next = idx + delta;
  if (next < 0 || next >= list.length) return;
  var item = list.splice(idx, 1)[0];
  list.splice(next, 0, item);
  saveBarLayout(layout);
}

function moveAcrossZone(fromZone, idx, toZone) {
  var layout = getBarLayout();
  var item = layout[fromZone].splice(idx, 1)[0];
  if (!item) return;
  layout[toZone].push(item);
  saveBarLayout(layout);
}

function removeFromZone(zone, idx) {
  var layout = getBarLayout();
  layout[zone].splice(idx, 1);
  saveBarLayout(layout);
}

function addWidgetToZone(zone, id) {
  var layout = getBarLayout();
  if (layout.left.indexOf(id) >= 0 || layout.center.indexOf(id) >= 0 || layout.right.indexOf(id) >= 0) return;
  layout[zone].push(id);
  saveBarLayout(layout);
}

/**
 * Dux BarEditor (refs/topbar-refs/dux-shell/quickshell/Modules/DBar/BarEditor.qml):
 * Visual 3-zone (Left / Center / Right) bar widget manager supporting cross-zone
 * movement, reordering, adding/removing, and live workspaceStyle / barStyle switching.
 */
function buildBarEditorSurface(ctx, opts) {
  var P = T.resolveTheme(ctx, opts && opts.themeName);
  var layout = getBarLayout();
  var wsStyle = String(storage.get('wsIndicatorStyle', 'pills') || 'pills');
  var barStyleOverride = String(storage.get('barStyleOverride', (opts && opts.barStyle) || 'pills') || 'pills');
  var placed = layout.left.concat(layout.center).concat(layout.right);
  var unplaced = ALL_WIDGET_IDS.filter(function (id) { return placed.indexOf(id) < 0; });

  function zoneColumn(zoneKey, title, prevZone, nextZone) {
    var list = layout[zoneKey];
    var rows = list.map(function (id, idx) {
      var meta = WIDGET_META[id] || { label: id, icon: 'square.grid.2x2' };
      return T.bentoCard([
        ui.row([
          ui.text(meta.label, { fontSize: 12, fontWeight: 'medium', colorRole: P.text, flex: 1, maxLines: 1 }),
          prevZone
            ? ui.button({ icon: 'chevron.left', padding: 3, radius: 7, bgRole: P.surfaceContainerHighest, colorRole: P.primary, onTap: function () { moveAcrossZone(zoneKey, idx, prevZone); } })
            : null,
          idx > 0
            ? ui.button({ icon: 'chevron.up', padding: 3, radius: 7, bgRole: P.surfaceContainerHighest, colorRole: P.text, onTap: function () { moveWithinZone(zoneKey, idx, -1); } })
            : null,
          idx < list.length - 1
            ? ui.button({ icon: 'chevron.down', padding: 3, radius: 7, bgRole: P.surfaceContainerHighest, colorRole: P.text, onTap: function () { moveWithinZone(zoneKey, idx, 1); } })
            : null,
          nextZone
            ? ui.button({ icon: 'chevron.right', padding: 3, radius: 7, bgRole: P.surfaceContainerHighest, colorRole: P.primary, onTap: function () { moveAcrossZone(zoneKey, idx, nextZone); } })
            : null,
          ui.button({ icon: 'xmark', padding: 3, radius: 7, bgRole: P.errorContainer, colorRole: P.error, onTap: function () { removeFromZone(zoneKey, idx); } })
        ], { gap: 3, align: 'center' })
      ], { radius: 12, padding: 7, bgRole: P.surfaceContainerHigh }, P);
    });
    return T.bentoCard([
      ui.text(title + ' (' + list.length + ')', { fontSize: 12, fontWeight: 'semibold', colorRole: P.primary }),
      rows.length > 0
        ? ui.column(rows, { gap: 5, align: 'stretch' })
        : ui.text('空区域', { fontSize: 11.5, colorRole: P.textMuted })
    ], { flex: 1, radius: 16, padding: 10, gap: 8, bgRole: P.surfaceContainer }, P);
  }

  var wsStyles = [
    { id: 'pills', label: '胶囊' },
    { id: 'dots', label: '圆点' },
    { id: 'lines', label: '细线' },
    { id: 'cards', label: '数字块' }
  ];

  return ui.surface({
    id: 'dux_shell.bar_editor',
    role: 'panel',
    enabled: true,
    layer: 'overlay',
    outputs: { scope: 'active' },
    placement: { mode: 'anchor', anchor: 'topCenter', width: 720, maxHeight: 580, insets: { top: 8, right: 12, bottom: 12, left: 12 } },
    lifecycle: { reserveWorkArea: false, dismissOnOutsideTap: true, hideOnFullscreen: true },
    chrome: { material: 'frameless', cornerRadius: 24, padding: 0, motion: 'subtle' },
    config: { exclusiveGroup: 'primary' },
    root: T.popoutShell([
      ui.row([
        ui.icon('slider.horizontal.3', { fontSize: 16, colorRole: P.primary }),
        ui.text('顶栏组件编辑器 (BarEditor)', { fontSize: 15, fontWeight: 'bold', colorRole: P.text, flex: 1 }),
        ui.button('恢复默认', {
          fontSize: 11.5, padding: 6, radius: 11, bgRole: P.surfaceContainerHigh, colorRole: P.textMuted,
          onTap: resetBarLayout
        })
      ], { gap: 8, align: 'center' }),
      ui.row([
        T.bentoCard([
          ui.row([
            ui.text('顶栏形态', { fontSize: 11.5, colorRole: P.textMuted }),
            ui.button('悬浮胶囊', {
              fontSize: 11, padding: 5, radius: 10,
              bgRole: barStyleOverride === 'pills' ? P.primary : P.surfaceContainerHigh,
              colorRole: barStyleOverride === 'pills' ? P.onPrimary : P.text,
              onTap: function () { storage.set('barStyleOverride', 'pills'); }
            }),
            ui.button('全宽深底条', {
              fontSize: 11, padding: 5, radius: 10,
              bgRole: barStyleOverride === 'solid' ? P.primary : P.surfaceContainerHigh,
              colorRole: barStyleOverride === 'solid' ? P.onPrimary : P.text,
              onTap: function () { storage.set('barStyleOverride', 'solid'); }
            })
          ], { gap: 6, align: 'center' })
        ], { flex: 1, radius: 14, padding: 8, bgRole: P.surfaceContainer }, P),
        T.bentoCard([
          ui.row(
            [ui.text('工作区指示', { fontSize: 11.5, colorRole: P.textMuted })].concat(
              wsStyles.map(function (st) {
                return ui.button(st.label, {
                  fontSize: 11, padding: 5, radius: 10,
                  bgRole: wsStyle === st.id ? P.primary : P.surfaceContainerHigh,
                  colorRole: wsStyle === st.id ? P.onPrimary : P.text,
                  onTap: function () { storage.set('wsIndicatorStyle', st.id); }
                });
              })
            ),
            { gap: 5, align: 'center' }
          )
        ], { flex: 1, radius: 14, padding: 8, bgRole: P.surfaceContainer }, P)
      ], { gap: 8, align: 'center' }),
      ui.row([
        zoneColumn('left', '左区 Left', null, 'center'),
        zoneColumn('center', '中区 Center', 'left', 'right'),
        zoneColumn('right', '右区 Right', 'center', null)
      ], { gap: 8, align: 'start' }),
      unplaced.length > 0
        ? T.bentoCard([
            ui.text('未启用组件 (点击加入右区)', { fontSize: 11.5, colorRole: P.textMuted }),
            ui.row(
              unplaced.map(function (id) {
                var meta = WIDGET_META[id] || { label: id };
                return ui.button('+ ' + meta.label, {
                  fontSize: 11, padding: 5, radius: 10, bgRole: P.secondaryContainer, colorRole: P.onSecondaryContainer,
                  onTap: function () { addWidgetToZone('right', id); }
                });
              }),
              { gap: 6, align: 'center' }
            )
          ], { radius: 14, padding: 9, gap: 6, bgRole: P.surfaceContainer }, P)
        : null
    ], {
      id: 'dux_bar_editor_shell',
      radius: 24,
      padding: 14,
      gap: 10,
      animate: { entrance: 'springPop', durationMs: 200, curve: 'defaultSpatial' }
    }, P)
  });
}

module.exports = {
  getBarLayout: getBarLayout,
  resetBarLayout: resetBarLayout,
  buildBarEditorSurface: buildBarEditorSurface
};
