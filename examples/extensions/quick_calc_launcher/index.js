/// <reference path="../../../docs/script-sdk/denial-shell.d.ts" />
'use strict';

var evaluator = require('./evaluator.js');

actions.register('copy_result', function (params) {
  var text = params && params.text !== undefined ? String(params.text) : '';
  if (!text) return;
  bus.publish('lastResult', text);
  actions.dispatch('clipboard.set_text', { text: text });
});

launcher.register({
  search: function (rawQuery) {
    var query = String(rawQuery || '').trim();
    var expr = query.indexOf('=') === 0 ? query.slice(1).trim() : query;
    if (!expr) {
      return [
        {
          id: 'calc_hint',
          name: 'Type math or unit conversion after =',
          subtitle: 'Examples: = 24 * 60 | = 72 f to c | = 100 usd | = 1920 / 16',
          icon: 'magnifyingglass'
        }
      ];
    }

    var conv = evaluator.convertUnits(expr);
    if (conv && conv.length > 0) {
      return conv.map(function (entry, idx) {
        return {
          id: 'conv_' + idx,
          name: '= ' + entry.value,
          subtitle: entry.subtitle + ' - Enter to copy',
          icon: 'sparkles',
          actionId: 'clipboard.set_text',
          params: { text: entry.value }
        };
      });
    }

    var num = evaluator.evalArithmetic(expr);
    if (num === null) return [];
    var formatted = evaluator.formatNumber(num);
    var items = [
      {
        id: 'calc_exact',
        name: '= ' + formatted,
        subtitle: expr + ' - Press Enter to copy to clipboard',
        icon: 'checkmark',
        actionId: 'clipboard.set_text',
        params: { text: formatted }
      }
    ];
    if (Number.isInteger(num) && Math.abs(num) <= 0xffffffff) {
      var hex = '0x' + (num >>> 0).toString(16).toUpperCase();
      items.push({
        id: 'calc_hex',
        name: hex,
        subtitle: 'Hexadecimal representation of ' + formatted + ' - Enter to copy',
        icon: 'terminal',
        actionId: 'clipboard.set_text',
        params: { text: hex }
      });
    }
    return items;
  },
  onActivate: function (payload) {
    var text = payload && payload.params && payload.params.text
      ? String(payload.params.text)
      : '';
    if (text) {
      bus.publish('lastResult', text);
      actions.dispatch('clipboard.set_text', { text: text });
    }
  }
});

module.exports = {
  render: function () {
    return null;
  }
};
