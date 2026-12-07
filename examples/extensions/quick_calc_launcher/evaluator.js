/// <reference path="../../../docs/script-sdk/denial-shell.d.ts" />
'use strict';

/**
 * Safe recursive-descent arithmetic evaluator and unit/currency converter
 * without eval() or dynamic Function compilation.
 */
function formatNumber(n) {
  if (!isFinite(n)) return '';
  if (Math.abs(n - Math.round(n)) < 1e-9) return String(Math.round(n));
  return String(Number(n.toFixed(6)));
}

var LENGTH_IN_METERS = {
  mm: 0.001,
  cm: 0.01,
  m: 1,
  km: 1000,
  in: 0.0254,
  ft: 0.3048,
  yd: 0.9144,
  mi: 1609.344
};

var MASS_IN_GRAMS = {
  mg: 0.001,
  g: 1,
  kg: 1000,
  oz: 28.349523125,
  lb: 453.59237,
  lbs: 453.59237
};

var DATA_IN_BYTES = {
  b: 1,
  kb: 1000,
  mb: 1e6,
  gb: 1e9,
  tb: 1e12,
  kib: 1024,
  mib: 1024 * 1024,
  gib: 1024 * 1024 * 1024,
  tib: 1024 * 1024 * 1024 * 1024
};

// Offline reference FX rates (1 USD = rate) clearly tagged as approx reference.
var FX_PER_USD = {
  usd: 1.0,
  cny: 7.24,
  rmb: 7.24,
  eur: 0.92,
  gbp: 0.79,
  jpy: 154.0,
  hkd: 7.81
};

function convertUnits(expr) {
  var cleaned = String(expr || '').trim();
  // Explicit "A unit1 to/in unit2"
  var pair = cleaned.match(/^(-?\d+(?:\.\d+)?)\s*([a-zA-Z]+)\s+(?:to|in)\s+([a-zA-Z]+)$/i);
  if (pair) {
    var val = parseFloat(pair[1]);
    var from = pair[2].toLowerCase();
    var to = pair[3].toLowerCase();
    if (!isFinite(val)) return null;

    if ((from === 'f' || from === 'c' || from === 'k') &&
        (to === 'f' || to === 'c' || to === 'k')) {
      var c = from === 'c' ? val : (from === 'f' ? (val - 32) * 5 / 9 : val - 273.15);
      var out = to === 'c' ? c : (to === 'f' ? (c * 9 / 5 + 32) : c + 273.15);
      var suffix = to === 'k' ? ' K' : (' °' + to.toUpperCase());
      return [{
        value: formatNumber(out) + suffix,
        raw: formatNumber(out),
        subtitle: val + ' ' + from.toUpperCase() + ' converted to ' + to.toUpperCase()
      }];
    }
    if (LENGTH_IN_METERS[from] && LENGTH_IN_METERS[to]) {
      var meters = val * LENGTH_IN_METERS[from];
      var resLen = meters / LENGTH_IN_METERS[to];
      return [{
        value: formatNumber(resLen) + ' ' + to,
        raw: formatNumber(resLen),
        subtitle: val + ' ' + from + ' to ' + to + ' (Length)'
      }];
    }
    if (MASS_IN_GRAMS[from] && MASS_IN_GRAMS[to]) {
      var grams = val * MASS_IN_GRAMS[from];
      var resMass = grams / MASS_IN_GRAMS[to];
      return [{
        value: formatNumber(resMass) + ' ' + to,
        raw: formatNumber(resMass),
        subtitle: val + ' ' + from + ' to ' + to + ' (Mass)'
      }];
    }
    if (DATA_IN_BYTES[from] && DATA_IN_BYTES[to]) {
      var bytes = val * DATA_IN_BYTES[from];
      var resData = bytes / DATA_IN_BYTES[to];
      return [{
        value: formatNumber(resData) + ' ' + to.toUpperCase(),
        raw: formatNumber(resData),
        subtitle: val + ' ' + from.toUpperCase() + ' to ' + to.toUpperCase() + ' (Data)'
      }];
    }
    if (FX_PER_USD[from] && FX_PER_USD[to]) {
      var usd = val / FX_PER_USD[from];
      var conv = usd * FX_PER_USD[to];
      return [{
        value: conv.toFixed(2) + ' ' + to.toUpperCase(),
        raw: conv.toFixed(2),
        subtitle: val + ' ' + from.toUpperCase() + ' (Approx offline ref rate)'
      }];
    }
  }

  // Shorthand currency conversion: "= 100 usd"
  var singleFx = cleaned.match(/^(\d+(?:\.\d+)?)\s*([a-zA-Z]{3})$/i);
  if (singleFx) {
    var amt = parseFloat(singleFx[1]);
    var cur = singleFx[2].toLowerCase();
    if (isFinite(amt) && FX_PER_USD[cur]) {
      var inUsd = amt / FX_PER_USD[cur];
      var targets = cur === 'cny' || cur === 'rmb'
        ? ['usd', 'eur', 'jpy']
        : ['cny', 'eur', 'usd'];
      var results = [];
      for (var i = 0; i < targets.length; i++) {
        var t = targets[i];
        if (t === cur) continue;
        var converted = (inUsd * FX_PER_USD[t]).toFixed(2);
        results.push({
          value: converted + ' ' + t.toUpperCase(),
          raw: converted,
          subtitle: amt + ' ' + cur.toUpperCase() + ' to ' + t.toUpperCase() + ' (Approx ref rate)'
        });
      }
      return results;
    }
  }
  return null;
}

function tokenize(expr) {
  var tokens = [];
  var i = 0;
  var s = String(expr || '');
  while (i < s.length) {
    var ch = s[i];
    if (/\s/.test(ch)) {
      i++;
      continue;
    }
    if (/[0-9.]/.test(ch)) {
      var num = '';
      var dots = 0;
      while (i < s.length && /[0-9.]/.test(s[i])) {
        if (s[i] === '.') dots++;
        num += s[i++];
      }
      if (dots > 1 || num === '.') return null;
      tokens.push({ type: 'num', value: parseFloat(num) });
      continue;
    }
    if (/[a-zA-Z]/.test(ch)) {
      var id = '';
      while (i < s.length && /[a-zA-Z0-9_]/.test(s[i])) id += s[i++];
      tokens.push({ type: 'id', value: id.toLowerCase() });
      continue;
    }
    if ('+-*/%^(),'.indexOf(ch) !== -1) {
      tokens.push({ type: 'op', value: ch });
      i++;
      continue;
    }
    return null;
  }
  return tokens;
}

function evalArithmetic(expr) {
  var tokens = tokenize(expr);
  if (!tokens || tokens.length === 0) return null;
  var pos = 0;

  function peek() { return tokens[pos] || null; }
  function consume() { return tokens[pos++]; }

  function parseExpression() {
    var left = parseTerm();
    while (peek() && peek().type === 'op' && (peek().value === '+' || peek().value === '-')) {
      var op = consume().value;
      var right = parseTerm();
      left = op === '+' ? left + right : left - right;
    }
    return left;
  }

  function parseTerm() {
    var left = parsePower();
    while (peek() && peek().type === 'op' &&
           (peek().value === '*' || peek().value === '/' || peek().value === '%')) {
      var op = consume().value;
      var right = parsePower();
      if (op === '*') left *= right;
      else if (op === '/') {
        if (right === 0) throw new Error('Division by zero');
        left /= right;
      } else {
        if (right === 0) throw new Error('Modulo by zero');
        left %= right;
      }
    }
    return left;
  }

  function parsePower() {
    var base = parseUnary();
    if (peek() && peek().type === 'op' && peek().value === '^') {
      consume();
      var exp = parsePower();
      return Math.pow(base, exp);
    }
    return base;
  }

  function parseUnary() {
    if (peek() && peek().type === 'op' && peek().value === '+') {
      consume();
      return parseUnary();
    }
    if (peek() && peek().type === 'op' && peek().value === '-') {
      consume();
      return -parseUnary();
    }
    return parsePrimary();
  }

  function parsePrimary() {
    var tok = peek();
    if (!tok) throw new Error('Unexpected end');
    if (tok.type === 'num') {
      consume();
      return tok.value;
    }
    if (tok.type === 'id') {
      consume();
      if (tok.value === 'pi') return Math.PI;
      if (tok.value === 'e') return Math.E;
      if (peek() && peek().type === 'op' && peek().value === '(') {
        consume();
        var arg = parseExpression();
        if (!peek() || peek().value !== ')') throw new Error('Missing )');
        consume();
        if (tok.value === 'sqrt') return Math.sqrt(arg);
        if (tok.value === 'abs') return Math.abs(arg);
        if (tok.value === 'round') return Math.round(arg);
        if (tok.value === 'floor') return Math.floor(arg);
        if (tok.value === 'ceil') return Math.ceil(arg);
        if (tok.value === 'sin') return Math.sin(arg);
        if (tok.value === 'cos') return Math.cos(arg);
      }
      throw new Error('Unknown symbol');
    }
    if (tok.type === 'op' && tok.value === '(') {
      consume();
      var val = parseExpression();
      if (!peek() || peek().value !== ')') throw new Error('Missing )');
      consume();
      return val;
    }
    throw new Error('Unexpected token');
  }

  try {
    var result = parseExpression();
    if (pos !== tokens.length || !isFinite(result)) return null;
    return result;
  } catch (_) {
    return null;
  }
}

exports.convertUnits = convertUnits;
exports.evalArithmetic = evalArithmetic;
exports.formatNumber = formatNumber;
