/// <reference path="../../../docs/script-sdk/denial-shell.d.ts" />
'use strict';

var T = require('./theme.js');
var Toast = require('./toast.js');

// ── 1. Multi-tab Notepad Popout (Modules/Notepad/Notepad.qml) ────────────────
function buildNotepadSurface(ctx, opts) {
  var P = T.resolveTheme(ctx, opts && opts.themeName);
  var tabs = storage.get('notepadTabs', [{ title: '笔记 1', body: '' }]);
  if (!Array.isArray(tabs) || tabs.length === 0) tabs = [{ title: '笔记 1', body: '' }];
  var activeIdx = Math.max(0, Math.min(tabs.length - 1, Number(state.get('notepadTabIdx', 0) || 0)));
  var fontSize = Math.max(10, Math.min(18, Number(storage.get('notepadFontSize', 12.5) || 12.5)));
  var curBody = String((tabs[activeIdx] && tabs[activeIdx].body) || '');
  var lines = curBody ? curBody.split('\n').length : 0;

  return ui.surface({
    id: 'dux_shell.notepad',
    role: 'panel',
    enabled: true,
    layer: 'overlay',
    outputs: { scope: 'active' },
    placement: { mode: 'anchor', anchor: 'topCenter', width: 420, maxHeight: 400, insets: { top: 6, right: 12, bottom: 12, left: 12 } },
    lifecycle: { reserveWorkArea: false, dismissOnOutsideTap: true, hideOnFullscreen: true },
    chrome: { material: 'frameless', cornerRadius: 24, padding: 0, motion: 'subtle' },
    config: { exclusiveGroup: 'primary' },
    root: T.popoutShell([
      ui.row([
        ui.row(
          tabs.map(function (t, i) {
            return ui.button(t.title || ('笔记 ' + (i + 1)), {
              fontSize: 11.5,
              padding: 6,
              radius: 12,
              bgRole: i === activeIdx ? P.primary : P.surfaceContainerHigh,
              colorRole: i === activeIdx ? P.onPrimary : P.text,
              onTap: function () { state.set('notepadTabIdx', i); }
            });
          }),
          { gap: 5, align: 'center', flex: 1 }
        ),
        tabs.length > 1
          ? ui.button({
              icon: 'xmark',
              padding: 5,
              radius: 10,
              bgRole: P.surfaceContainerHigh,
              colorRole: P.textMuted,
              onTap: function () {
                var next = tabs.slice();
                next.splice(activeIdx, 1);
                storage.set('notepadTabs', next);
                state.set('notepadTabIdx', Math.max(0, activeIdx - 1));
              }
            })
          : null,
        ui.button('+', {
          fontSize: 13,
          padding: 6,
          radius: 12,
          bgRole: P.secondaryContainer,
          colorRole: P.onSecondaryContainer,
          onTap: function () {
            var next = tabs.slice();
            next.push({ title: '笔记 ' + (next.length + 1), body: '' });
            storage.set('notepadTabs', next);
            state.set('notepadTabIdx', next.length - 1);
          }
        })
      ], { gap: 6, align: 'center' }),
      ui.input({
        id: 'dux_pack_notepad_input',
        placeholder: '在此记录临时想法 (自动保存)…',
        value: curBody,
        multiline: true,
        fontSize: fontSize,
        height: 215,
        onChanged: function (p) {
          var next = tabs.slice();
          next[activeIdx] = { title: next[activeIdx].title, body: String((p && p.value) || '') };
          storage.set('notepadTabs', next);
        }
      }),
      ui.row([
        ui.text(curBody.length + ' 字  ' + lines + ' 行', { fontSize: 11.5, colorRole: P.textMuted, flex: 1 }),
        ui.button('复制', {
          fontSize: 11,
          padding: 5,
          radius: 10,
          bgRole: P.secondaryContainer,
          colorRole: P.onSecondaryContainer,
          onTap: function () {
            if (curBody) {
              actions.dispatch('clipboard.set_text', { text: curBody });
              Toast.showToast('已复制当前笔记到剪贴板', 'info');
            }
          }
        }),
        ui.button('A-', { fontSize: 11, padding: 5, radius: 10, bgRole: P.surfaceContainerHigh, colorRole: P.text, onTap: function () { storage.set('notepadFontSize', Math.max(10, fontSize - 1)); } }),
        ui.button('A+', { fontSize: 11, padding: 5, radius: 10, bgRole: P.surfaceContainerHigh, colorRole: P.text, onTap: function () { storage.set('notepadFontSize', Math.min(18, fontSize + 1)); } })
      ], { gap: 6, align: 'center' })
    ], { id: 'dux_pack_notepad_shell', radius: 24, padding: 14 }, P)
  });
}

// ── 2. Clipboard History Popout ──────────────────────────────────────────────
function buildClipboardSurface(ctx, opts) {
  var P = T.resolveTheme(ctx, opts && opts.themeName);
  var clip = (ctx.busData && ctx.busData.clipboard) || {};
  var items = Array.isArray(clip.items) ? clip.items : [];
  var query = String(state.get('clipSearch', '') || '').trim().toLowerCase();
  var editId = state.get('clipEditId', null);
  var editText = String(state.get('clipEditText', '') || '');

  var filtered = items.filter(function (it) {
    if (!query) return true;
    return String(it.preview || '').toLowerCase().indexOf(query) >= 0 ||
      String(it.sourceAppId || '').toLowerCase().indexOf(query) >= 0;
  }).slice(0, 15);

  var editorBox = editId !== null
    ? T.bentoCard([
        ui.text('编辑剪贴板文本', { fontSize: 11.5, fontWeight: 'semibold', colorRole: P.primary }),
        ui.input({
          id: 'dux_pack_clip_editor',
          value: editText,
          multiline: true,
          height: 76,
          onChanged: function (p) { state.set('clipEditText', String((p && p.value) || '')); }
        }),
        ui.row([
          ui.spacer(1),
          ui.button('取消', { fontSize: 11, padding: 5, radius: 10, bgRole: P.surfaceContainerHigh, colorRole: P.textMuted, onTap: function () { state.set('clipEditId', null); } }),
          ui.button('保存并复制', {
            fontSize: 11,
            padding: 5,
            radius: 10,
            bgRole: P.primary,
            colorRole: P.onPrimary,
            onTap: function () {
              if (editText) {
                actions.dispatch('clipboard.set_text', { text: editText });
                Toast.showToast('已保存并复制到剪贴板', 'info');
              }
              state.set('clipEditId', null);
            }
          })
        ], { gap: 6, align: 'center' })
      ], { radius: 14, padding: 10, borderColorRole: P.primary }, P)
    : null;

  var rows = filtered.map(function (entry) {
    return T.bentoCard([
      ui.row([
        entry.isImage && entry.thumbnailPath
          ? ui.image(entry.thumbnailPath, { width: 38, height: 38, radius: 8 })
          : null,
        ui.column([
          ui.text(T.trunc(entry.preview || (entry.isImage ? '[图片]' : '(empty)'), 64), {
            fontSize: 12,
            colorRole: P.text,
            maxLines: 2
          }),
          entry.sourceAppId
            ? ui.text(String(entry.sourceAppId), { fontSize: 10.5, colorRole: P.textMuted, maxLines: 1 })
            : null
        ], { gap: 2, align: 'start', flex: 1 }),
        !entry.isImage
          ? ui.button({
              icon: 'slider.horizontal.3',
              padding: 5,
              radius: 10,
              bgRole: editId === entry.id ? P.primaryContainer : P.surfaceContainerHigh,
              colorRole: editId === entry.id ? P.onPrimaryContainer : P.textMuted,
              onTap: function () {
                state.set('clipEditId', entry.id);
                state.set('clipEditText', String(entry.preview || ''));
              }
            })
          : null,
        ui.button({
          icon: 'lock.fill',
          padding: 5,
          radius: 10,
          bgRole: entry.pinned ? P.primaryContainer : P.surfaceContainerHigh,
          colorRole: entry.pinned ? P.onPrimaryContainer : P.textMuted,
          onTap: { id: 'clipboard.toggle_pin', params: { id: entry.id } }
        }),
        ui.button({
          icon: 'xmark',
          padding: 5,
          radius: 10,
          bgRole: P.errorContainer,
          colorRole: P.error,
          onTap: { id: 'clipboard.delete', params: { id: entry.id } }
        })
      ], { gap: 7, align: 'center' })
    ], {
      radius: 14,
      padding: 9,
      bgRole: P.surfaceContainerHigh,
      borderColorRole: entry.active ? P.primary : P.cardBorder,
      onTap: function () {
        actions.dispatch('clipboard.activate', { id: entry.id });
        Toast.showToast('已复制到剪贴板', 'info');
      }
    }, P);
  });

  return ui.surface({
    id: 'dux_shell.clipboard',
    role: 'panel',
    enabled: true,
    layer: 'overlay',
    outputs: { scope: 'active' },
    placement: { mode: 'anchor', anchor: 'topTrailing', width: 390, maxHeight: 500, insets: { top: 6, right: 140, bottom: 12, left: 12 } },
    lifecycle: { reserveWorkArea: false, dismissOnOutsideTap: true, hideOnFullscreen: true },
    chrome: { material: 'frameless', cornerRadius: 24, padding: 0, motion: 'subtle' },
    config: { exclusiveGroup: 'primary' },
    root: T.popoutShell([
      ui.row([
        T.clipboardIcon(16, P.primary),
        ui.text('剪贴板历史', { fontSize: 14, fontWeight: 'semibold', colorRole: P.text, flex: 1 }),
        items.length > 0
          ? ui.button('清空', { fontSize: 11, padding: 5, radius: 10, bgRole: P.surfaceContainerHigh, colorRole: P.textMuted, onTap: 'clipboard.clear' })
          : null
      ], { gap: 8, align: 'center' }),
      ui.input({
        id: 'dux_pack_clip_search',
        placeholder: '搜索剪贴板记录…',
        value: query,
        onChanged: function (p) { state.set('clipSearch', String((p && p.value) || '')); }
      }),
      editorBox,
      rows.length > 0
        ? ui.scroll(rows, { gap: 6, maxHeight: 310, align: 'stretch' })
        : ui.text('暂无剪贴板记录', { fontSize: 12, colorRole: P.textMuted })
    ], { id: 'dux_pack_clip_shell', radius: 24, padding: 14 }, P)
  });
}

// ── 3. ProcessList / System Monitor 4-Tab Popout (Modules/ProcessList/) ──────
function buildSysmonSurface(ctx, opts) {
  var P = T.resolveTheme(ctx, opts && opts.themeName);
  var tel = (ctx.busData && ctx.busData.telemetry) || {};
  var host = tel.host || {};
  var cpu = tel.cpu || {};
  var mem = tel.memory || {};
  var net = tel.network || {};
  var allProcs = Array.isArray(tel.topProcesses) ? tel.topProcesses : [];
  var disks = Array.isArray(tel.disks) ? tel.disks : [];

  var activeTab = String(state.get('sysmonTab', 'processes') || 'processes');
  var query = String(state.get('sysmonSearch', '') || '').trim().toLowerCase();
  var sortBy = String(state.get('sysmonSort', 'cpu') || 'cpu');
  var selectedPid = String(state.get('sysmonPid', '') || '');
  var perfDev = String(state.get('sysmonPerfDev', 'cpu') || 'cpu');

  var cpuP = Math.round(Number(cpu.percent || 0));
  var ramP = Math.round(Number(mem.ramPercent || 0));
  var swapP = Math.round(Number(mem.swapPercent || 0));
  var tempC = cpu.tempC !== undefined ? Math.round(Number(cpu.tempC)) : null;

  // Header + ProcessSummary strip (ProcessSystemHeader.qml + ProcessSummary.qml)
  var headerRow = ui.row([
    T.cpuIcon(18, P.primary),
    ui.text('系统监视器', { fontSize: 15, fontWeight: 'bold', colorRole: P.text }),
    ui.text(String(host.hostname || 'sheng'), { fontSize: 12, colorRole: P.textMuted }),
    ui.spacer(1),
    ui.card([
      ui.row([
        ui.spacer({ width: 8, height: 1 }),
        ui.text('CPU ' + cpuP + '%', { fontSize: 11.5, fontWeight: 'semibold', tabularFigures: true, colorRole: cpuP >= 80 ? P.error : P.primary }),
        ui.spacer({ width: 8, height: 1 })
      ], { gap: 0, align: 'center' })
    ], { height: 26, radius: 13, cornerRadii: [13, 13, 13, 13], padding: 0, align: 'center', bgRole: P.surfaceContainerHigh, atomOptions: { exactRadius: true, bleed: true } }),
    ui.card([
      ui.row([
        ui.spacer({ width: 8, height: 1 }),
        ui.text('RAM ' + ramP + '%', { fontSize: 11.5, fontWeight: 'semibold', tabularFigures: true, colorRole: ramP >= 85 ? P.warning : P.secondary }),
        ui.spacer({ width: 8, height: 1 })
      ], { gap: 0, align: 'center' })
    ], { height: 26, radius: 13, cornerRadii: [13, 13, 13, 13], padding: 0, align: 'center', bgRole: P.surfaceContainerHigh, atomOptions: { exactRadius: true, bleed: true } })
  ], { gap: 8, align: 'center' });

  // 4-tab segmented bar: Processes / Performance / Disks / System
  var tabDefs = [
    { id: 'processes', label: '进程' },
    { id: 'performance', label: '性能' },
    { id: 'disks', label: '磁盘' },
    { id: 'system', label: '系统' }
  ];
  var tabRow = ui.row(
    tabDefs.map(function (t) {
      var sel = activeTab === t.id;
      return ui.card([
        ui.text(t.label, {
          fontSize: 12,
          fontWeight: sel ? 'semibold' : 'medium',
          colorRole: sel ? P.onSecondaryContainer : P.textMuted
        })
      ], {
        flex: 1,
        height: 32,
        radius: 16,
        cornerRadii: [16, 16, 16, 16],
        padding: 0,
        align: 'center',
        bgRole: sel ? P.secondaryContainer : P.surfaceContainerHigh,
        atomOptions: { exactRadius: true, ripple: true, bleed: true },
        onTap: function () { state.set('sysmonTab', t.id); }
      });
    }),
    { gap: 6, align: 'center' }
  );

  var bodyNode;
  if (activeTab === 'performance') {
    // DeviceRail (left) + DevicePane (right) matching Modules/ProcessList/PerformanceView.qml
    var devDefs = [
      { id: 'cpu', label: 'CPU', sub: cpuP + '%', col: P.primary },
      { id: 'memory', label: '内存', sub: ramP + '%', col: P.secondary },
      { id: 'network', label: '网络', sub: String(net.rxLabel || '0 KB/s'), col: P.tertiary },
      { id: 'disk', label: '磁盘', sub: (tel.rootDisk ? Math.round(Number(tel.rootDisk.usedPercent || 0)) : 0) + '%', col: P.warning }
    ];
    var rail = ui.column(
      devDefs.map(function (d) {
        var sel = perfDev === d.id;
        return T.bentoCard([
          ui.text(d.label, { fontSize: 12, fontWeight: 'semibold', colorRole: sel ? P.onSecondaryContainer : P.text }),
          ui.text(d.sub, { fontSize: 11, tabularFigures: true, colorRole: sel ? P.onSecondaryContainer : d.col, maxLines: 1 })
        ], {
          radius: 14,
          padding: 10,
          gap: 2,
          bgRole: sel ? P.secondaryContainer : P.surfaceContainerHigh,
          borderColorRole: sel ? P.primary : P.cardBorder,
          onTap: function () { state.set('sysmonPerfDev', d.id); }
        }, P);
      }),
      { width: 124, gap: 6, align: 'stretch' }
    );

    var paneKids;
    if (perfDev === 'memory') {
      paneKids = [
        ui.row([
          ui.text('物理内存与交换分区', { fontSize: 13, fontWeight: 'semibold', colorRole: P.text, flex: 1 }),
          ui.text(ramP + '%', { fontSize: 14, fontWeight: 'bold', tabularFigures: true, colorRole: P.secondary })
        ], { gap: 6, align: 'center' }),
        ui.bar({ valueExpr: String(ramP), maxValue: 100, height: 10, colorRole: P.secondary }),
        ui.text(mem.ramLabel ? String(mem.ramLabel) : ('RAM 已用 ' + ramP + '%'), { fontSize: 11.5, colorRole: P.textMuted }),
        ui.divider({ opacity: 0.14 }),
        ui.row([
          ui.text('Swap 交换区', { fontSize: 12, colorRole: P.text, flex: 1 }),
          ui.text(swapP + '%', { fontSize: 12, fontWeight: 'semibold', tabularFigures: true, colorRole: P.tertiary })
        ], { gap: 6, align: 'center' }),
        ui.bar({ valueExpr: String(swapP), maxValue: 100, height: 8, colorRole: P.tertiary })
      ];
    } else if (perfDev === 'network') {
      paneKids = [
        ui.row([
          ui.text('实时网络吞吐', { fontSize: 13, fontWeight: 'semibold', colorRole: P.text, flex: 1 }),
          ui.text('↓ ' + (net.rxLabel || '0 KB/s') + '  ↑ ' + (net.txLabel || '0 KB/s'), { fontSize: 11.5, tabularFigures: true, colorRole: P.tertiary })
        ], { gap: 6, align: 'center' }),
        ui.chart({ seriesExpr: 'telemetry.network.rxHistory', height: 110, colorRole: P.tertiary }),
        ui.text('接口 ' + String(net.interfaceName || 'wlan0'), { fontSize: 11.5, colorRole: P.textMuted })
      ];
    } else if (perfDev === 'disk') {
      var rDisk = tel.rootDisk || {};
      var rPct = Math.round(Number(rDisk.usedPercent || 0));
      paneKids = [
        ui.row([
          ui.text('根分区存储', { fontSize: 13, fontWeight: 'semibold', colorRole: P.text, flex: 1 }),
          ui.text(rPct + '%', { fontSize: 14, fontWeight: 'bold', tabularFigures: true, colorRole: rPct >= 90 ? P.error : P.warning })
        ], { gap: 6, align: 'center' }),
        ui.bar({ valueExpr: String(rPct), maxValue: 100, height: 10, colorRole: rPct >= 90 ? P.error : P.warning }),
        ui.text('挂载点 ' + String(rDisk.mountPoint || '/') + '  已用 ' + rPct + '%', { fontSize: 11.5, colorRole: P.textMuted })
      ];
    } else {
      paneKids = [
        ui.row([
          ui.text('处理器占用率', { fontSize: 13, fontWeight: 'semibold', colorRole: P.text, flex: 1 }),
          ui.text(cpuP + '%', { fontSize: 14, fontWeight: 'bold', tabularFigures: true, colorRole: P.primary })
        ], { gap: 6, align: 'center' }),
        ui.chart({ seriesExpr: 'telemetry.cpu.history', height: 115, colorRole: P.primary }),
        ui.row([
          ui.text(cpu.model ? T.trunc(cpu.model, 32) : 'CPU 核心负载', { fontSize: 11.5, colorRole: P.textMuted, flex: 1 }),
          tempC !== null ? ui.text('温度 ' + tempC + '°C', { fontSize: 11.5, colorRole: P.tertiary }) : null
        ], { gap: 6, align: 'center' })
      ];
    }

    bodyNode = ui.row([
      rail,
      T.bentoCard(paneKids, { flex: 1, radius: 16, padding: 14, gap: 10, bgRole: P.surfaceContainer }, P)
    ], { gap: 10, align: 'start' });
  } else if (activeTab === 'disks') {
    bodyNode = ui.scroll(
      disks.length > 0
        ? disks.slice(0, 8).map(function (dk) {
            var p = Math.round(Number(dk.usedPercent || 0));
            var col = p >= 90 ? P.error : (p >= 75 ? P.warning : P.primary);
            return T.bentoCard([
              ui.row([
                T.diskIcon(15, col),
                ui.text(String(dk.mountPoint || '/'), { fontSize: 12.5, fontWeight: 'semibold', colorRole: P.text, flex: 1 }),
                ui.text(p + '%', { fontSize: 12.5, fontWeight: 'bold', tabularFigures: true, colorRole: col })
              ], { gap: 8, align: 'center' }),
              ui.bar({ valueExpr: String(p), maxValue: 100, height: 8, colorRole: col }),
              dk.fsType || dk.device
                ? ui.text(String(dk.device || '') + (dk.fsType ? '  ' + dk.fsType : ''), { fontSize: 11, colorRole: P.textMuted })
                : null
            ], { radius: 14, padding: 11, gap: 6, bgRole: P.surfaceContainerHigh }, P);
          })
        : [ui.text('暂无磁盘分区数据', { fontSize: 12, colorRole: P.textMuted })],
      { gap: 7, maxHeight: 340, align: 'stretch' }
    );
  } else if (activeTab === 'system') {
    var facts = [
      { k: '主机名', v: String(host.hostname || 'sheng') },
      { k: '用户', v: String(host.user || 'xinyang') },
      { k: '操作系统', v: String(host.os || 'Linux') },
      { k: '内核版本', v: String(host.kernel || '--') },
      { k: '合成器', v: String(host.compositor || 'deniald (Wayland)') },
      { k: '运行时间', v: String(host.uptime || '--') }
    ];
    bodyNode = T.bentoCard(
      facts.map(function (f) {
        return ui.row([
          ui.text(f.k, { fontSize: 12, colorRole: P.textMuted, width: 92 }),
          ui.text(f.v, { fontSize: 12.5, fontWeight: 'medium', colorRole: P.text, flex: 1, maxLines: 1 })
        ], { gap: 8, align: 'center' });
      }),
      { radius: 16, padding: 14, gap: 10, bgRole: P.surfaceContainer },
      P
    );
  } else {
    // Processes tab: Search + Sort Filter Chips + ProcessRows + ProcessDetailStrip
    var list = allProcs.filter(function (pr) {
      if (!query) return true;
      return String(pr.name || '').toLowerCase().indexOf(query) >= 0 ||
        String(pr.pid || '').indexOf(query) >= 0;
    }).slice();
    list.sort(function (a, b) {
      if (sortBy === 'mem') return (Number(b.memPercent) || 0) - (Number(a.memPercent) || 0);
      if (sortBy === 'name') return String(a.name || '').localeCompare(String(b.name || ''));
      return (Number(b.cpuPercent) || 0) - (Number(a.cpuPercent) || 0);
    });

    var sortChips = [
      { id: 'cpu', label: '按 CPU' },
      { id: 'mem', label: '按内存' },
      { id: 'name', label: '按名称' }
    ].map(function (s) {
      var sel = sortBy === s.id;
      return ui.card([
        ui.row([
          ui.spacer({ width: 9, height: 1 }),
          ui.text(s.label, { fontSize: 11, fontWeight: sel ? 'semibold' : 'medium', colorRole: sel ? P.onPrimary : P.textMuted }),
          ui.spacer({ width: 9, height: 1 })
        ], { gap: 0, align: 'center' })
      ], {
        height: 28,
        radius: 14,
        cornerRadii: [14, 14, 14, 14],
        padding: 0,
        align: 'center',
        bgRole: sel ? P.primary : P.surfaceContainerHigh,
        atomOptions: { exactRadius: true, ripple: true, bleed: true },
        onTap: function () { state.set('sysmonSort', s.id); }
      });
    });

    var procRows = list.slice(0, 14).map(function (pr) {
      var pidStr = String(pr.pid || '');
      var isSel = selectedPid !== '' && selectedPid === pidStr;
      var cpuVal = Number(pr.cpuPercent || 0);
      var memVal = Number(pr.memPercent || 0);
      var kids = [
        ui.row([
          ui.text(T.trunc(pr.name || ('PID ' + pidStr), 24), { fontSize: 12, fontWeight: isSel ? 'semibold' : 'medium', colorRole: P.text, flex: 1 }),
          ui.text(pidStr ? ('#' + pidStr) : '', { fontSize: 10.5, tabularFigures: true, colorRole: P.textMuted, width: 56 }),
          ui.text(cpuVal.toFixed(1) + '%', { fontSize: 11.5, fontWeight: 'semibold', tabularFigures: true, colorRole: cpuVal >= 50 ? P.error : P.primary, width: 50 }),
          ui.text(memVal.toFixed(1) + '%', { fontSize: 11.5, tabularFigures: true, colorRole: P.secondary, width: 48 })
        ], { gap: 6, align: 'center' })
      ];
      if (isSel) {
        kids.push(
          ui.divider({ opacity: 0.14 }),
          ui.row([
            ui.text('PID ' + pidStr + '  CPU ' + cpuVal.toFixed(1) + '%  RAM ' + memVal.toFixed(1) + '%', {
              fontSize: 11,
              colorRole: P.textMuted,
              flex: 1
            }),
            ui.button('复制 PID', {
              fontSize: 10.5,
              padding: 4,
              radius: 8,
              bgRole: P.secondaryContainer,
              colorRole: P.onSecondaryContainer,
              onTap: function () {
                actions.dispatch('clipboard.set_text', { text: pidStr });
                Toast.showToast('已复制 PID ' + pidStr, 'info');
              }
            })
          ], { gap: 6, align: 'center' })
        );
      }
      return T.bentoCard(kids, {
        radius: 12,
        padding: 8,
        gap: 6,
        bgRole: isSel ? P.surfaceContainerHighest : P.surfaceContainerHigh,
        borderColorRole: isSel ? P.primary : P.cardBorder,
        onTap: function () { state.set('sysmonPid', isSel ? '' : pidStr); }
      }, P);
    });

    bodyNode = ui.column([
      ui.row([
        ui.input({
          id: 'dux_pack_sysmon_search',
          placeholder: '搜索进程名或 PID…',
          value: query,
          flex: 1,
          onChanged: function (p) { state.set('sysmonSearch', String((p && p.value) || '')); }
        }),
        ui.row(sortChips, { gap: 5, align: 'center' })
      ], { gap: 8, align: 'center' }),
      ui.row([
        ui.text('进程名称', { fontSize: 10.5, colorRole: P.textMuted, flex: 1 }),
        ui.text('PID', { fontSize: 10.5, colorRole: P.textMuted, width: 56 }),
        ui.text('CPU', { fontSize: 10.5, colorRole: P.textMuted, width: 50 }),
        ui.text('RAM', { fontSize: 10.5, colorRole: P.textMuted, width: 48 })
      ], { gap: 6, align: 'center' }),
      procRows.length > 0
        ? ui.scroll(procRows, { gap: 5, maxHeight: 280, align: 'stretch' })
        : ui.text('未匹配到进程', { fontSize: 12, colorRole: P.textMuted })
    ], { gap: 8, align: 'stretch' });
  }

  return ui.surface({
    id: 'dux_shell.sysmon',
    role: 'panel',
    enabled: true,
    layer: 'overlay',
    outputs: { scope: 'active' },
    placement: { mode: 'anchor', anchor: 'topTrailing', width: 560, maxHeight: 540, insets: { top: 6, right: 64, bottom: 12, left: 12 } },
    lifecycle: { reserveWorkArea: false, dismissOnOutsideTap: true, hideOnFullscreen: true },
    chrome: { material: 'frameless', cornerRadius: 24, padding: 0, motion: 'subtle' },
    config: { exclusiveGroup: 'primary' },
    root: T.popoutShell([
      headerRow,
      tabRow,
      bodyNode
    ], { id: 'dux_pack_sysmon_shell', radius: 24, padding: 14, gap: 10 }, P)
  });
}

// ── 4. Battery & Power Profile Popout ────────────────────────────────────────
function buildBatterySurface(ctx, opts) {
  var P = T.resolveTheme(ctx, opts && opts.themeName);
  var bat = (ctx.busData && ctx.busData.battery) || {};
  var pwr = (ctx.busData && ctx.busData.power) || {};
  var cap = Math.round(Number(bat.percent || 0));
  var watts = typeof bat.powerWatts === 'number' ? bat.powerWatts.toFixed(1) + ' W' : '';
  var profs = [
    { id: 'power-saver', zh: '省电' },
    { id: 'balanced', zh: '平衡' },
    { id: 'performance', zh: '性能' }
  ];
  return ui.surface({
    id: 'dux_shell.battery',
    role: 'panel',
    enabled: true,
    layer: 'overlay',
    outputs: { scope: 'active' },
    placement: { mode: 'anchor', anchor: 'topTrailing', width: 330, maxHeight: 280, insets: { top: 6, right: 90, bottom: 12, left: 12 } },
    lifecycle: { reserveWorkArea: false, dismissOnOutsideTap: true, hideOnFullscreen: true },
    chrome: { material: 'frameless', cornerRadius: 24, padding: 0, motion: 'subtle' },
    config: { exclusiveGroup: 'primary' },
    root: T.popoutShell([
      ui.row([
        ui.icon(bat.charging ? 'bolt.fill' : 'battery.75', { fontSize: 17, colorRole: bat.charging ? P.success : P.primary }),
        ui.text('电池 ' + cap + '%', { fontSize: 15, fontWeight: 'bold', colorRole: P.text, flex: 1 }),
        watts ? ui.text(watts, { fontSize: 12, colorRole: P.textMuted, tabularFigures: true }) : null
      ], { gap: 8, align: 'center' }),
      ui.bar({ valueExpr: String(cap), maxValue: 100, height: 10, colorRole: bat.charging ? P.success : P.primary }),
      ui.text('电源性能模式', { fontSize: 12, colorRole: P.textMuted }),
      ui.row(
        profs.map(function (pr) {
          var isP = String(pwr.profile || '') === pr.id;
          return ui.button(pr.zh, {
            flex: 1,
            fontSize: 12,
            padding: 8,
            radius: 14,
            bgRole: isP ? P.primary : P.surfaceContainerHigh,
            colorRole: isP ? P.onPrimary : P.text,
            onTap: function () {
              actions.dispatch('power.set_profile', { profile: pr.id });
              Toast.showToast('电源模式已切换为 ' + pr.zh, 'info');
            }
          });
        }),
        { gap: 6, align: 'center' }
      )
    ], { id: 'dux_pack_battery_shell', radius: 24, padding: 14 }, P)
  });
}

var _powerHoldTimer = null;

function _cancelPowerHold() {
  if (_powerHoldTimer) {
    try { timers.clearInterval(_powerHoldTimer); } catch (_) {}
    _powerHoldTimer = null;
  }
  state.set('powerConfirmId', '');
  state.set('powerHoldPct', 0);
}

// ── 5. PowerMenu 3x2 Grid / List + Keyboard Nav + Animated Hold Progress ─────
// Matches refs/topbar-refs/dux-shell/quickshell/Modules/PowerMenu/PowerMenuContent.qml
function buildPowerSurface(ctx, opts) {
  var P = T.resolveTheme(ctx, opts && opts.themeName);
  var actionsList = [
    { id: 'lock', key: 'L', icon: 'lock', label: '锁屏', action: 'power.lock', danger: false, needsConfirm: false },
    { id: 'logout', key: 'O', iconNode: function (c) { return T.logoutIcon(20, c); }, label: '注销', action: 'power.logout', danger: false, needsConfirm: true },
    { id: 'suspend', key: 'S', icon: 'moon', label: '休眠待机', action: 'power.suspend', danger: false, needsConfirm: true },
    { id: 'hibernate', key: 'H', icon: 'bolt.fill', label: '深度休眠', action: 'power.hibernate', danger: false, needsConfirm: true },
    { id: 'reboot', key: 'R', icon: 'arrow.clockwise', label: '重新启动', action: 'power.reboot', danger: true, needsConfirm: true },
    { id: 'shutdown', key: 'P', icon: 'power.circle', label: '关闭电源', action: 'power.shutdown', danger: true, needsConfirm: true }
  ];

  var selIdx = Math.max(0, Math.min(5, Number(state.get('powerSelIdx', 0) || 0)));
  var confirmId = String(state.get('powerConfirmId', '') || '');
  var holdPct = Math.max(0, Math.min(100, Number(state.get('powerHoldPct', 0) || 0)));
  var gridLayout = storage.get('powerGridLayout', true) !== false;
  var confirmItem = null;
  for (var k = 0; k < actionsList.length; k++) {
    if (actionsList[k].id === confirmId) { confirmItem = actionsList[k]; break; }
  }

  function triggerPowerItem(it, idx) {
    state.set('powerSelIdx', idx);
    if (!it.needsConfirm) {
      _cancelPowerHold();
      actions.dispatch(it.action);
      return;
    }
    if (confirmId === it.id) {
      _cancelPowerHold();
      return;
    }
    _cancelPowerHold();
    state.set('powerConfirmId', it.id);
    state.set('powerHoldPct', 4);
    if (typeof timers !== 'undefined' && timers.setInterval) {
      _powerHoldTimer = timers.setInterval(60, function () {
        var cur = Number(state.get('powerHoldPct', 0) || 0) + 4;
        if (cur >= 100) {
          var act = it.action;
          _cancelPowerHold();
          actions.dispatch(act);
          return;
        }
        state.set('powerHoldPct', cur);
      });
    }
  }

  function buildTile(it, idx) {
    var isSel = selIdx === idx;
    var isConfirming = confirmId === it.id;
    var iconFg = it.danger ? P.error : P.onSecondaryContainer;
    var iconBg = it.danger ? P.errorContainer : P.secondaryContainer;
    if (!gridLayout) {
      return T.bentoCard([
        ui.row([
          ui.card([
            it.iconNode ? it.iconNode(iconFg) : ui.icon(it.icon, { fontSize: 16, colorRole: iconFg })
          ], {
            width: 34, height: 34, radius: 17, cornerRadii: [17, 17, 17, 17], padding: 0, align: 'center',
            bgRole: iconBg, borderWidth: 0, atomOptions: { exactRadius: true, bleed: true }
          }),
          ui.text(it.label, { fontSize: 13, fontWeight: isSel || isConfirming ? 'semibold' : 'medium', colorRole: it.danger ? P.error : P.text, flex: 1 }),
          ui.text(isConfirming ? ('执行中 ' + holdPct + '% (点击取消)') : it.key, { fontSize: 11, colorRole: isConfirming ? (it.danger ? P.error : P.primary) : P.textMuted })
        ], { gap: 10, align: 'center' }),
        isConfirming
          ? ui.bar({ valueExpr: String(holdPct), maxValue: 100, height: 4, colorRole: it.danger ? P.error : P.primary })
          : null
      ], {
        id: 'power_row_' + it.id,
        radius: 16, padding: 9, gap: 6,
        bgRole: isConfirming ? (it.danger ? T.withAlpha(P.errorContainer, 0.72) : P.primaryContainer) : P.surfaceContainerHigh,
        borderColorRole: isSel || isConfirming ? (it.danger ? P.error : P.primary) : undefined,
        onTap: function () { triggerPowerItem(it, idx); }
      }, P);
    }
    return ui.card([
      ui.column([
        ui.card([
          it.iconNode ? it.iconNode(iconFg) : ui.icon(it.icon, { fontSize: 20, colorRole: iconFg })
        ], {
          width: 44, height: 44, radius: 22, cornerRadii: [22, 22, 22, 22], padding: 0, align: 'center',
          bgRole: iconBg, borderWidth: 0, atomOptions: { exactRadius: true, bleed: true }
        }),
        ui.text(it.label, { fontSize: 12.5, fontWeight: isSel || isConfirming ? 'semibold' : 'medium', colorRole: it.danger ? P.error : P.text }),
        isConfirming
          ? ui.bar({ valueExpr: String(holdPct), maxValue: 100, height: 4, colorRole: it.danger ? P.error : P.primary })
          : ui.text(it.key, { fontSize: 10, colorRole: P.textMuted })
      ], { gap: 5, align: 'center' })
    ], {
      id: 'power_tile_' + it.id,
      flex: 1, height: 108, radius: 20, cornerRadii: [20, 20, 20, 20], padding: 8, align: 'center',
      bgRole: isConfirming ? (it.danger ? T.withAlpha(P.errorContainer, 0.72) : P.primaryContainer) : P.surfaceContainerHigh,
      borderWidth: isSel || isConfirming ? 1.8 : 0,
      borderColorRole: isConfirming ? (it.danger ? P.error : P.primary) : P.primary,
      stateStyles: T.tileStates(P, false),
      atomOptions: { exactRadius: true, ripple: true, bleed: false },
      onTap: function () { triggerPowerItem(it, idx); }
    });
  }

  var confirmStrip = confirmItem
    ? T.bentoCard([
        ui.row([
          ui.text('即将执行「' + confirmItem.label + '」 (' + holdPct + '%)', {
            fontSize: 12.5, fontWeight: 'semibold', colorRole: confirmItem.danger ? P.error : P.text, flex: 1
          }),
          ui.button('取消', {
            fontSize: 11.5, padding: 6, radius: 10, bgRole: P.surfaceContainerHighest, colorRole: P.text,
            onTap: _cancelPowerHold
          })
        ], { gap: 8, align: 'center' }),
        ui.bar({ valueExpr: String(holdPct), maxValue: 100, height: 6, colorRole: confirmItem.danger ? P.error : P.primary })
      ], { radius: 14, padding: 10, gap: 6, bgRole: P.surfaceContainer }, P)
    : ui.text('方向键选择  回车开始倒计时确认  Esc 取消', { fontSize: 11, colorRole: P.textMuted });

  var shortcuts = [
    { keys: 'ArrowRight', action: function () { _cancelPowerHold(); state.set('powerSelIdx', (selIdx + 1) % 6); } },
    { keys: 'ArrowLeft', action: function () { _cancelPowerHold(); state.set('powerSelIdx', (selIdx + 5) % 6); } },
    { keys: 'ArrowDown', action: function () { _cancelPowerHold(); state.set('powerSelIdx', (selIdx + (gridLayout ? 3 : 1)) % 6); } },
    { keys: 'ArrowUp', action: function () { _cancelPowerHold(); state.set('powerSelIdx', (selIdx + (gridLayout ? 3 : 5)) % 6); } },
    { keys: 'Enter', action: function () { triggerPowerItem(actionsList[selIdx], selIdx); } },
    { keys: 'Escape', action: function () { _cancelPowerHold(); actions.dispatch('panel.close'); } }
  ];

  var bodyItems = gridLayout
    ? [
        ui.row([buildTile(actionsList[0], 0), buildTile(actionsList[1], 1), buildTile(actionsList[2], 2)], { gap: 8, align: 'center' }),
        ui.row([buildTile(actionsList[3], 3), buildTile(actionsList[4], 4), buildTile(actionsList[5], 5)], { gap: 8, align: 'center' })
      ]
    : actionsList.map(function (it, idx) { return buildTile(it, idx); });

  return ui.surface({
    id: 'dux_shell.power',
    role: 'panel',
    enabled: true,
    layer: 'overlay',
    outputs: { scope: 'active' },
    placement: { mode: 'anchor', anchor: 'center', width: gridLayout ? 420 : 340, maxHeight: gridLayout ? 380 : 480, insets: { top: 12, right: 12, bottom: 12, left: 12 } },
    lifecycle: { reserveWorkArea: false, dismissOnOutsideTap: true, hideOnFullscreen: true },
    chrome: { material: 'frameless', cornerRadius: 24, padding: 0, motion: 'subtle' },
    config: { exclusiveGroup: 'primary' },
    root: T.popoutShell(
      [
        ui.row([
          ui.icon('power.circle', { fontSize: 16, colorRole: P.primary }),
          ui.text('电源选项', { fontSize: 14, fontWeight: 'semibold', colorRole: P.text, flex: 1 }),
          ui.button(gridLayout ? '列表' : '网格', {
            fontSize: 11, padding: 5, radius: 10, bgRole: P.surfaceContainerHigh, colorRole: P.textMuted,
            onTap: function () { storage.set('powerGridLayout', !gridLayout); }
          })
        ], { gap: 8, align: 'center' })
      ].concat(bodyItems).concat([confirmStrip]),
      {
        id: 'dux_pack_power_shell',
        radius: 24,
        padding: 14,
        gap: 10,
        shortcuts: shortcuts,
        animate: { entrance: 'springPop', durationMs: 200, curve: 'defaultSpatial' }
      },
      P
    )
  });
}

module.exports = {
  buildNotepadSurface: buildNotepadSurface,
  buildClipboardSurface: buildClipboardSurface,
  buildSysmonSurface: buildSysmonSurface,
  buildBatterySurface: buildBatterySurface,
  buildPowerSurface: buildPowerSurface
};
