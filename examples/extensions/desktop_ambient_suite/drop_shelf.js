/// <reference path="../../../docs/script-sdk/denial-shell.d.ts" />
'use strict';

var STORAGE_KEY = 'shelfItems';
var MAX_SHELF_ITEMS = 6;

function loadShelfItems() {
  var saved = storage.get(STORAGE_KEY, []);
  return Array.isArray(saved) ? saved : [];
}

function saveShelfItems(items) {
  storage.set(STORAGE_KEY, items.slice(0, MAX_SHELF_ITEMS));
}

function basenameOf(rawPath) {
  var clean = String(rawPath || '').replace(/\/+$/, '');
  var idx = clean.lastIndexOf('/');
  return idx >= 0 ? clean.slice(idx + 1) : clean;
}

function addDroppedPayload(drop) {
  var items = loadShelfItems().slice();
  var paths = Array.isArray(drop.paths) ? drop.paths : [];
  var uris = Array.isArray(drop.uris) ? drop.uris : [];
  var text = typeof drop.text === 'string' ? drop.text.trim() : '';
  var mimeType = typeof drop.mimeType === 'string' ? drop.mimeType : 'text/plain';

  var added = [];
  if (paths.length > 0) {
    for (var i = 0; i < paths.length && added.length < 4; i++) {
      var p = String(paths[i]);
      added.push({
        id: 'f_' + Date.now() + '_' + i,
        kind: 'file',
        label: basenameOf(p) || p,
        subtitle: p,
        payload: p,
        path: p,
        uri: uris[i] ? String(uris[i]) : ''
      });
    }
  } else if (uris.length > 0) {
    for (var j = 0; j < uris.length && added.length < 4; j++) {
      var u = String(uris[j]);
      added.push({
        id: 'u_' + Date.now() + '_' + j,
        kind: 'link',
        label: u.length > 28 ? u.slice(0, 28) + '...' : u,
        subtitle: mimeType,
        payload: u,
        uri: u
      });
    }
  } else if (text.length > 0) {
    var singleLine = text.replace(/\s+/g, ' ');
    added.push({
      id: 't_' + Date.now(),
      kind: 'text',
      label: singleLine.length > 26 ? singleLine.slice(0, 26) + '...' : singleLine,
      subtitle: text.length + ' chars',
      payload: text
    });
  } else if (Number(drop.byteLength || 0) > 0) {
    added.push({
      id: 'b_' + Date.now(),
      kind: 'binary',
      label: 'Dropped ' + mimeType,
      subtitle: Math.round(Number(drop.byteLength) / 1024) + ' KiB',
      payload: mimeType
    });
  }

  if (added.length > 0) {
    saveShelfItems(added.concat(items));
  }
}

function removeShelfItem(itemId) {
  var next = loadShelfItems().filter(function (it) {
    return it && it.id !== itemId;
  });
  saveShelfItems(next);
}

function clearShelfItems() {
  saveShelfItems([]);
}

function buildShelfItemChip(item) {
  var iconName = item.kind === 'file'
    ? 'folder'
    : (item.kind === 'link' ? 'globe' : 'doc');
  var drag = {};
  if (item.path) drag.path = item.path;
  if (item.uri) drag.uri = item.uri;
  if (item.payload) drag.text = item.payload;

  return ui.card(
    [
      ui.row(
        [
          ui.icon(iconName, { fontSize: 13, colorRole: 'accent' }),
          ui.column(
            [
              ui.text(String(item.label || 'Pinned item'), {
                fontSize: 12,
                fontWeight: 'medium',
                maxLines: 1,
                colorRole: 'primary'
              }),
              ui.text(String(item.subtitle || 'Click or drag to copy'), {
                fontSize: 10.5,
                maxLines: 1,
                colorRole: 'secondary'
              })
            ],
            { flex: 1, gap: 1, align: 'start' }
          ),
          ui.button({
            id: 'shelf_rm_' + item.id,
            icon: 'xmark',
            padding: 4,
            radius: 8,
            onTap: function () {
              removeShelfItem(item.id);
            }
          })
        ],
        { gap: 8, align: 'center' }
      )
    ],
    {
      id: 'shelf_chip_' + item.id,
      bgRole: 'surface',
      radius: 12,
      padding: 8,
      dragSource: drag,
      tooltip: 'Click or drag out to copy'
    }
  );
}

function buildDropShelfSurface() {
  var items = loadShelfItems();

  var header = ui.row(
    [
      ui.icon('folder', { fontSize: 14, colorRole: 'accent' }),
      ui.text('Drop Shelf', {
        zhText: '拖放暂存架',
        fontSize: 13,
        fontWeight: 'semibold',
        colorRole: 'primary',
        flex: 1
      }),
      items.length > 0
        ? ui.button('Clear', {
            id: 'shelf_clear_all',
            zhText: '清空',
            icon: 'trash',
            fontSize: 11,
            padding: 5,
            radius: 8,
            onTap: clearShelfItems
          })
        : ui.text('Wayland DnD', {
            fontSize: 10.5,
            colorRole: 'secondary'
          })
    ],
    { gap: 8, align: 'center' }
  );

  var zoneBody = items.length > 0
    ? ui.column(
        items.map(buildShelfItemChip),
        { gap: 6, align: 'stretch' }
      )
    : ui.column(
        [
          ui.icon('plus.circle', { fontSize: 22, colorRole: 'accent' }),
          ui.text('Drop files, URLs, or text', {
            zhText: '拖入文件、链接或文本以暂存',
            fontSize: 12,
            fontWeight: 'medium',
            colorRole: 'primary'
          }),
          ui.text('Persisted in pack storage', {
            zhText: '自动持久化，点按或拖出即可复用',
            fontSize: 10.5,
            colorRole: 'secondary'
          })
        ],
        { gap: 4, padding: 14, align: 'center' }
      );

  return ui.surface({
    id: 'desktop_ambient_suite.drop_shelf',
    role: 'desktopLayer',
    layer: 'desktopControls',
    xNorm: 0.96,
    yNorm: 0.12,
    pivotX: 1.0,
    pivotY: 0.0,
    width: 272,
    insets: { top: 44, left: 24, right: 24, bottom: 24 },
    material: 'blur',
    cornerRadius: 18,
    padding: 12,
    clickThrough: false,
    root: ui.column(
      [
        header,
        ui.dropZone([zoneBody], {
          id: 'ambient_wayland_dropzone',
          radius: 14,
          padding: 8,
          mimeTypes: [
            'text/uri-list',
            'text/plain',
            'text/plain;charset=utf-8',
            'image/png',
            'image/jpeg'
          ],
          onDrop: addDroppedPayload
        })
      ],
      { gap: 10, align: 'stretch' }
    )
  });
}

exports.buildDropShelfSurface = buildDropShelfSurface;
