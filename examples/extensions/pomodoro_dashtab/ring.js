/// <reference path="../../../docs/script-sdk/denial-shell.d.ts" />
'use strict';

/**
 * Draws a sleek circular countdown progress ring for the Pomodoro DashTab.
 */
function buildPomodoroRingCommands(progress, phase) {
  var size = 148;
  var cx = size / 2;
  var cy = size / 2;
  var pad = 14;
  var span = size - pad * 2;
  var clamped = Math.max(0.0, Math.min(1.0, Number(progress) || 0));
  var accent = phase === 'break' ? '#30D158' : '#FF6B57';
  var sweep = Math.max(0.08, clamped * Math.PI * 2);

  return [
    // Subtle glow backdrop
    {
      kind: 'radialGradient',
      x: cx,
      y: cy,
      r: span * 0.56,
      colors: [accent, '#00000000'],
      stops: [0.0, 1.0]
    },
    // Base ring track
    {
      kind: 'circle',
      x: cx,
      y: cy,
      r: span / 2,
      stroke: '#FFFFFF',
      strokeWidth: 7,
      opacity: 0.14
    },
    // Active progress arc
    {
      kind: 'arc',
      x: pad,
      y: pad,
      w: span,
      h: span,
      startAngle: -Math.PI / 2,
      sweepAngle: sweep,
      stroke: accent,
      strokeWidth: 7.5,
      cap: 'round'
    }
  ];
}

function formatClock(totalSeconds) {
  var sec = Math.max(0, Math.floor(Number(totalSeconds) || 0));
  var m = Math.floor(sec / 60);
  var s = sec % 60;
  return (m < 10 ? '0' : '') + m + ':' + (s < 10 ? '0' : '') + s;
}

exports.buildPomodoroRingCommands = buildPomodoroRingCommands;
exports.formatClock = formatClock;
