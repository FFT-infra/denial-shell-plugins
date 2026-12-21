/// <reference path="../../../docs/script-sdk/denial-shell.d.ts" />
'use strict';

var T = require('./theme.js');
var Toast = require('./toast.js');
var BarEditor = require('./bar_editor.js');

var THEME_SWATCHES = [
  { id: 'purple', label: 'Purple (默认)', color: '#D0BCFF' },
  { id: 'blue', label: 'Blue', color: '#42A5F5' },
  { id: 'green', label: 'Green', color: '#81C995' },
  { id: 'orange', label: 'Orange', color: '#FFB74D' },
  { id: 'cyan', label: 'Cyan', color: '#4DD0E1' },
  { id: 'dynamic', label: '动态壁纸 HCT', color: '#B39DDB' }
];

var NAV_PAGES = [
  { id: 'appearance', label: '主题与色彩', icon: 'paintbrush.fill' },
  { id: 'bar', label: '顶栏与工作区', icon: 'rectangle.stack' },
  { id: 'cc', label: '控制中心与仪表盘', icon: 'slider.horizontal.3' },
  { id: 'osd', label: 'OSD 与灵动岛', icon: 'speaker.wave.3.fill' },
  { id: 'desktop', label: 'Dock 与桌面组件', icon: 'macwindow' }
];

function toggleRow(title, subtitle, value, onToggle, P) {
  return T.bentoCard([
    ui.row([
      ui.column([
        ui.text(title, { fontSize: 13, fontWeight: 'semibold', colorRole: P.text }),
        subtitle ? ui.text(subtitle, { fontSize: 11.5, colorRole: P.textMuted }) : null
      ], { gap: 2, align: 'start', flex: 1 }),
      ui.card([
        ui.row([
          ui.spacer({ width: 10, height: 1 }),
          ui.text(value ? '已开启' : '已关闭', { fontSize: 11.5, fontWeight: 'semibold', colorRole: value ? P.onPrimary : P.textMuted }),
          ui.spacer({ width: 10, height: 1 })
        ], { gap: 0, align: 'center' })
      ], {
        height: 30, radius: 15, cornerRadii: [15, 15, 15, 15], padding: 0, align: 'center',
        bgRole: value ? P.primary : P.surfaceContainerHighest, borderWidth: 0,
        atomOptions: { exactRadius: true, ripple: true, bleed: true },
        onTap: onToggle
      })
    ], { gap: 10, align: 'center' })
  ], { radius: 16, padding: 12, bgRole: P.surfaceContainerHigh }, P);
}

/**
 * Pure JS Dux Settings Hub (refs/topbar-refs/dux-shell/quickshell/Modules/Settings/):
 * 2-pane M3 Expressive settings window controlling every Dux theme, bar, CC,
 * DDash, OSD, DIsland, Dock, and Desktop Widget preference live in 2ms.
 */
function buildSettingsSurface(ctx, opts) {
  var P = T.resolveTheme(ctx, opts && opts.themeName);
  var page = String(state.get('duxSettingsPage', 'appearance') || 'appearance');
  var curTheme = String(storage.get('themeNameOverride', (opts && opts.themeName) || 'purple') || 'purple');
  var curScheme = String(state.get('duxColorScheme', null) || storage.get('colorSchemeOverride', 'dark') || 'dark');
  var curBarStyle = String(storage.get('barStyleOverride', (opts && opts.barStyle) || 'pills') || 'pills');
  var curWsStyle = String(storage.get('wsIndicatorStyle', 'pills') || 'pills');
  var curOsdPos = String(storage.get('osdPosition', 'bottomCenter') || 'bottomCenter');
  var islandOn = storage.get('enableIsland', false) === true;
  var dockOn = storage.get('enableDock', opts && opts.showDock === true) === true;
  var desktopWidgetsOn = storage.get('enableDesktopWidgets', false) === true;

  var sidebar = ui.column(
    NAV_PAGES.map(function (np) {
      var sel = page === np.id;
      return ui.card([
        ui.row([
          ui.spacer({ width: 12, height: 1 }),
          ui.icon(np.icon, { fontSize: 15, colorRole: sel ? P.onSecondaryContainer : P.textMuted }),
          ui.spacer({ width: 10, height: 1 }),
          ui.text(np.label, { fontSize: 12.5, fontWeight: sel ? 'semibold' : 'medium', colorRole: sel ? P.onSecondaryContainer : P.text, flex: 1 }),
          ui.spacer({ width: 10, height: 1 })
        ], { gap: 0, align: 'center' })
      ], {
        height: 40, radius: 20, cornerRadii: [20, 20, 20, 20], padding: 0, align: 'center',
        bgRole: sel ? P.secondaryContainer : 'none', borderWidth: 0,
        atomOptions: { exactRadius: true, ripple: true, bleed: true },
        onTap: function () { state.set('duxSettingsPage', np.id); }
      });
    }).concat([
      ui.spacer(1),
      ui.button('宿主系统设置', {
        icon: 'gear', fontSize: 12, padding: 9, radius: 14,
        bgRole: P.surfaceContainerHigh, colorRole: P.text,
        onTap: { id: 'dialog.open', params: { kind: 'settings' } }
      })
    ]),
    { width: 196, gap: 6, align: 'stretch' }
  );

  var paneNodes = [];
  if (page === 'appearance') {
    paneNodes.push(
      ui.text('主题与色彩 (StockThemes.js)', { fontSize: 16, fontWeight: 'bold', colorRole: P.text }),
      T.bentoCard([
        ui.text('选择配色方案', { fontSize: 12, colorRole: P.textMuted }),
        ui.row(
          THEME_SWATCHES.slice(0, 3).map(function (sw) {
            var sel = curTheme === sw.id;
            return T.bentoCard([
              ui.row([
                ui.card([], { width: 18, height: 18, radius: 9, cornerRadii: [9, 9, 9, 9], padding: 0, bgRole: sw.color, atomOptions: { exactRadius: true, bleed: true } }),
                ui.text(sw.label, { fontSize: 12, fontWeight: sel ? 'semibold' : 'medium', colorRole: sel ? P.onSecondaryContainer : P.text, flex: 1 })
              ], { gap: 8, align: 'center' })
            ], {
              flex: 1, radius: 14, padding: 10, bgRole: sel ? P.secondaryContainer : P.surfaceContainerHigh,
              onTap: function () {
                storage.set('themeNameOverride', sw.id);
                Toast.showToast('主题已切换为 ' + sw.label, 'info');
              }
            }, P);
          }),
          { gap: 8, align: 'center' }
        ),
        ui.row(
          THEME_SWATCHES.slice(3, 6).map(function (sw) {
            var sel = curTheme === sw.id;
            return T.bentoCard([
              ui.row([
                ui.card([], { width: 18, height: 18, radius: 9, cornerRadii: [9, 9, 9, 9], padding: 0, bgRole: sw.color, atomOptions: { exactRadius: true, bleed: true } }),
                ui.text(sw.label, { fontSize: 12, fontWeight: sel ? 'semibold' : 'medium', colorRole: sel ? P.onSecondaryContainer : P.text, flex: 1 })
              ], { gap: 8, align: 'center' })
            ], {
              flex: 1, radius: 14, padding: 10, bgRole: sel ? P.secondaryContainer : P.surfaceContainerHigh,
              onTap: function () {
                storage.set('themeNameOverride', sw.id);
                Toast.showToast('主题已切换为 ' + sw.label, 'info');
              }
            }, P);
          }),
          { gap: 8, align: 'center' }
        )
      ], { radius: 18, padding: 14, gap: 10, bgRole: P.surfaceContainer }, P),
      T.bentoCard([
        ui.text('明暗极性', { fontSize: 12, colorRole: P.textMuted }),
        ui.row(
          [
            { id: 'dark', label: '深色 (默认)' },
            { id: 'light', label: '浅色' },
            { id: 'system', label: '跟随系统' }
          ].map(function (m) {
            var sel = curScheme === m.id;
            return ui.button(m.label, {
              flex: 1, fontSize: 12, padding: 8, radius: 12,
              bgRole: sel ? P.primary : P.surfaceContainerHigh,
              colorRole: sel ? P.onPrimary : P.text,
              onTap: function () {
                state.set('duxColorScheme', m.id);
                storage.set('colorSchemeOverride', m.id);
              }
            });
          }),
          { gap: 8, align: 'center' }
        )
      ], { radius: 18, padding: 14, gap: 10, bgRole: P.surfaceContainer }, P)
    );
  } else if (page === 'bar') {
    paneNodes.push(
      ui.text('顶栏 DBar 与工作区', { fontSize: 16, fontWeight: 'bold', colorRole: P.text }),
      T.bentoCard([
        ui.text('顶栏形态', { fontSize: 12, colorRole: P.textMuted }),
        ui.row([
          ui.button('悬浮胶囊 (Pills)', {
            flex: 1, fontSize: 12, padding: 9, radius: 12,
            bgRole: curBarStyle === 'pills' ? P.primary : P.surfaceContainerHigh,
            colorRole: curBarStyle === 'pills' ? P.onPrimary : P.text,
            onTap: function () { storage.set('barStyleOverride', 'pills'); }
          }),
          ui.button('全宽深底条 (Solid)', {
            flex: 1, fontSize: 12, padding: 9, radius: 12,
            bgRole: curBarStyle === 'solid' ? P.primary : P.surfaceContainerHigh,
            colorRole: curBarStyle === 'solid' ? P.onPrimary : P.text,
            onTap: function () { storage.set('barStyleOverride', 'solid'); }
          })
        ], { gap: 8, align: 'center' })
      ], { radius: 18, padding: 14, gap: 10, bgRole: P.surfaceContainer }, P),
      T.bentoCard([
        ui.text('工作区指示器风格 (BarMetrics.qml)', { fontSize: 12, colorRole: P.textMuted }),
        ui.row(
          [
            { id: 'pills', label: '胶囊' },
            { id: 'dots', label: '圆点' },
            { id: 'lines', label: '细线' },
            { id: 'cards', label: '数字块' }
          ].map(function (st) {
            return ui.button(st.label, {
              flex: 1, fontSize: 12, padding: 8, radius: 12,
              bgRole: curWsStyle === st.id ? P.primary : P.surfaceContainerHigh,
              colorRole: curWsStyle === st.id ? P.onPrimary : P.text,
              onTap: function () { storage.set('wsIndicatorStyle', st.id); }
            });
          }),
          { gap: 6, align: 'center' }
        )
      ], { radius: 18, padding: 14, gap: 10, bgRole: P.surfaceContainer }, P),
      T.bentoCard([
        ui.row([
          ui.column([
            ui.text('顶栏三区组件编排器', { fontSize: 13, fontWeight: 'semibold', colorRole: P.text }),
            ui.text('可视化调整左 / 中 / 右区组件顺序与显隐', { fontSize: 11.5, colorRole: P.textMuted })
          ], { gap: 2, align: 'start', flex: 1 }),
          ui.button('打开 BarEditor', {
            fontSize: 12, padding: 8, radius: 12, bgRole: P.primary, colorRole: P.onPrimary,
            onTap: { id: 'surface.toggle', params: { surfaceId: 'dux_shell.bar_editor' } }
          })
        ], { gap: 10, align: 'center' })
      ], { radius: 18, padding: 14, bgRole: P.surfaceContainerHigh }, P)
    );
  } else if (page === 'cc') {
    var clockStyle = String(storage.get('dashClockStyle', 'digital') || 'digital');
    var rightPane = String(storage.get('dashRightPane', 'notifications') || 'notifications');
    paneNodes.push(
      ui.text('控制中心与 DDash 仪表盘', { fontSize: 16, fontWeight: 'bold', colorRole: P.text }),
      T.bentoCard([
        ui.row([
          ui.column([
            ui.text('恢复 Control Center 默认 7 列布局', { fontSize: 13, fontWeight: 'semibold', colorRole: P.text }),
            ui.text('还原全部 10 个默认磁贴顺序与大小', { fontSize: 11.5, colorRole: P.textMuted })
          ], { gap: 2, align: 'start', flex: 1 }),
          ui.button('重置', {
            fontSize: 12, padding: 8, radius: 12, bgRole: P.secondaryContainer, colorRole: P.onSecondaryContainer,
            onTap: function () {
              storage.set('ccTiles', null);
              storage.set('ccCompactTiles', []);
              Toast.showToast('已恢复控制中心默认布局', 'info');
            }
          })
        ], { gap: 10, align: 'center' })
      ], { radius: 18, padding: 14, bgRole: P.surfaceContainerHigh }, P),
      T.bentoCard([
        ui.text('DDash 概览时钟样式', { fontSize: 12, colorRole: P.textMuted }),
        ui.row([
          ui.button('数字大字', {
            flex: 1, fontSize: 12, padding: 8, radius: 12,
            bgRole: clockStyle === 'digital' ? P.primary : P.surfaceContainerHigh,
            colorRole: clockStyle === 'digital' ? P.onPrimary : P.text,
            onTap: function () { storage.set('dashClockStyle', 'digital'); }
          }),
          ui.button('模拟表盘', {
            flex: 1, fontSize: 12, padding: 8, radius: 12,
            bgRole: clockStyle === 'analog' ? P.primary : P.surfaceContainerHigh,
            colorRole: clockStyle === 'analog' ? P.onPrimary : P.text,
            onTap: function () { storage.set('dashClockStyle', 'analog'); }
          })
        ], { gap: 8, align: 'center' }),
        ui.text('DDash 概览右侧大卡', { fontSize: 12, colorRole: P.textMuted }),
        ui.row([
          ui.button('嵌入通知中心', {
            flex: 1, fontSize: 12, padding: 8, radius: 12,
            bgRole: rightPane === 'notifications' ? P.primary : P.surfaceContainerHigh,
            colorRole: rightPane === 'notifications' ? P.onPrimary : P.text,
            onTap: function () { storage.set('dashRightPane', 'notifications'); }
          }),
          ui.button('用户与竖向系统监控', {
            flex: 1, fontSize: 12, padding: 8, radius: 12,
            bgRole: rightPane === 'system' ? P.primary : P.surfaceContainerHigh,
            colorRole: rightPane === 'system' ? P.onPrimary : P.text,
            onTap: function () { storage.set('dashRightPane', 'system'); }
          })
        ], { gap: 8, align: 'center' })
      ], { radius: 18, padding: 14, gap: 10, bgRole: P.surfaceContainer }, P)
    );
  } else if (page === 'osd') {
    paneNodes.push(
      ui.text('OSD 浮层与 DIsland 灵动岛', { fontSize: 16, fontWeight: 'bold', colorRole: P.text }),
      T.bentoCard([
        ui.text('OSD 弹出位置与方向', { fontSize: 12, colorRole: P.textMuted }),
        ui.row(
          [
            { id: 'bottomCenter', label: '底部居中 (默认)' },
            { id: 'topCenter', label: '顶部居中' },
            { id: 'rightCenter', label: '右侧竖排' }
          ].map(function (pos) {
            return ui.button(pos.label, {
              flex: 1, fontSize: 12, padding: 8, radius: 12,
              bgRole: curOsdPos === pos.id ? P.primary : P.surfaceContainerHigh,
              colorRole: curOsdPos === pos.id ? P.onPrimary : P.text,
              onTap: function () { storage.set('osdPosition', pos.id); }
            });
          }),
          { gap: 8, align: 'center' }
        )
      ], { radius: 18, padding: 14, gap: 10, bgRole: P.surfaceContainer }, P),
      toggleRow(
        '启用 DIsland 灵动岛',
        '顶部居中实时活动胶囊，点击展开媒体、通知与番茄钟计时器',
        islandOn,
        function () { storage.set('enableIsland', !islandOn); },
        P
      )
    );
  } else {
    paneNodes.push(
      ui.text('Dock 与桌面小组件', { fontSize: 16, fontWeight: 'bold', colorRole: P.text }),
      toggleRow(
        '底部悬浮 Dock (Modules/Dock)',
        '在屏幕底部显示 M3 胶囊应用栏与运行中窗口指示条',
        dockOn,
        function () { storage.set('enableDock', !dockOn); },
        P
      ),
      toggleRow(
        '桌面常驻时钟与系统监控小组件',
        '在壁纸层显示大字时钟天气卡与 CPU / RAM / 磁盘状态卡',
        desktopWidgetsOn,
        function () { storage.set('enableDesktopWidgets', !desktopWidgetsOn); },
        P
      )
    );
  }

  return ui.surface({
    id: 'dux_shell.settings',
    role: 'panel',
    enabled: true,
    layer: 'overlay',
    outputs: { scope: 'active' },
    placement: { mode: 'anchor', anchor: 'center', width: 740, maxHeight: 540, insets: { top: 16, right: 16, bottom: 16, left: 16 } },
    lifecycle: { reserveWorkArea: false, dismissOnOutsideTap: true, hideOnFullscreen: true },
    chrome: { material: 'frameless', cornerRadius: 24, padding: 0, motion: 'subtle' },
    config: { exclusiveGroup: 'primary' },
    root: T.popoutShell([
      ui.row([
        T.distroEmblem(18, P.primary),
        ui.text('Dux Shell 外观与行为设置', { fontSize: 15, fontWeight: 'bold', colorRole: P.text, flex: 1 }),
        ui.card([
          ui.icon('xmark', { fontSize: 13, colorRole: P.textMuted })
        ], {
          width: 30, height: 30, radius: 15, cornerRadii: [15, 15, 15, 15], padding: 0, align: 'center',
          bgRole: P.surfaceContainerHigh, borderWidth: 0, atomOptions: { exactRadius: true, ripple: true, bleed: true },
          onTap: 'panel.close'
        })
      ], { gap: 10, align: 'center' }),
      ui.divider({ opacity: 0.12 }),
      ui.row([
        sidebar,
        ui.column(paneNodes, { flex: 1, gap: 10, align: 'stretch' })
      ], { gap: 14, align: 'start' })
    ], {
      id: 'dux_settings_shell',
      radius: 24,
      padding: 16,
      gap: 10,
      animate: { entrance: 'springPop', durationMs: 200, curve: 'defaultSpatial' }
    }, P)
  });
}

module.exports = {
  buildSettingsSurface: buildSettingsSurface
};
