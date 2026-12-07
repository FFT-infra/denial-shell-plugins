/// <reference path="../../../docs/script-sdk/denial-shell.d.ts" />
'use strict';

var ringMod = require('./ring.js');

settings.define([
  {
    key: 'workMinutes',
    kind: 'intRange',
    label: 'Focus Duration',
    description: 'Length of each deep focus interval in minutes',
    defaultValue: 25,
    min: 5,
    max: 60,
    step: 5,
    unit: 'min'
  },
  {
    key: 'breakMinutes',
    kind: 'intRange',
    label: 'Break Duration',
    description: 'Length of each rest interval in minutes',
    defaultValue: 5,
    min: 1,
    max: 30,
    step: 1,
    unit: 'min'
  }
]);

var _tickHandle = null;

function phaseTotalSeconds(phase) {
  var workMin = Math.max(1, Number(settings.get('workMinutes', 25) || 25));
  var breakMin = Math.max(1, Number(settings.get('breakMinutes', 5) || 5));
  return (phase === 'break' ? breakMin : workMin) * 60;
}

function stopTicker() {
  if (_tickHandle) {
    timers.clear(_tickHandle);
    _tickHandle = null;
  }
}

function ensureTicker() {
  if (_tickHandle) return;
  _tickHandle = timers.setInterval(1000, function () {
    if (state.get('running', false) !== true) {
      stopTicker();
      return;
    }
    var phase = String(state.get('phase', 'work') || 'work');
    var rem = Number(state.get('remainingSec', phaseTotalSeconds(phase)));
    if (rem > 1) {
      state.set('remainingSec', rem - 1);
      return;
    }
    // Phase completed!
    stopTicker();
    state.set('running', false);
    if (phase === 'work') {
      var done = Number(storage.get('completedSessions', 0) || 0) + 1;
      storage.set('completedSessions', done);
      state.set('phase', 'break');
      state.set('remainingSec', phaseTotalSeconds('break'));
    } else {
      state.set('phase', 'work');
      state.set('remainingSec', phaseTotalSeconds('work'));
    }
  });
}

function toggleTimer() {
  var running = state.get('running', false) === true;
  if (running) {
    stopTicker();
    state.set('running', false);
  } else {
    var phase = String(state.get('phase', 'work') || 'work');
    if (state.get('remainingSec', null) === null) {
      state.set('remainingSec', phaseTotalSeconds(phase));
    }
    state.set('running', true);
    ensureTicker();
  }
}

function resetTimer() {
  stopTicker();
  var phase = String(state.get('phase', 'work') || 'work');
  state.set('running', false);
  state.set('remainingSec', phaseTotalSeconds(phase));
}

function switchPhase(nextPhase) {
  stopTicker();
  state.set('running', false);
  state.set('phase', nextPhase);
  state.set('remainingSec', phaseTotalSeconds(nextPhase));
}

function clearCompletedSessions() {
  storage.set('completedSessions', 0);
}

onInit(function () {
  var phase = String(state.get('phase', 'work') || 'work');
  if (state.get('remainingSec', null) === null) {
    state.set('remainingSec', phaseTotalSeconds(phase));
  }
  if (state.get('running', false) === true) {
    ensureTicker();
  }
});

onBeforeReload(function () {
  stopTicker();
});

onUnload(function () {
  stopTicker();
});

module.exports = function () {
  var phase = String(state.get('phase', 'work') || 'work');
  var running = state.get('running', false) === true;
  var total = phaseTotalSeconds(phase);
  var remRaw = state.get('remainingSec', total);
  var rem = typeof remRaw === 'number' && isFinite(remRaw) ? Math.max(0, Math.min(total, remRaw)) : total;
  var progress = total > 0 ? (rem / total) : 1.0;
  var sessions = Number(storage.get('completedSessions', 0) || 0);

  var phaseTitle = phase === 'break' ? 'Rest Break' : 'Focus Sprint';
  var phaseZh = phase === 'break' ? '短暂休息' : '专注冲刺';
  var workMin = Math.round(phaseTotalSeconds('work') / 60);
  var breakMin = Math.round(phaseTotalSeconds('break') / 60);

  var tabRoot = ui.column(
    [
      ui.row(
        [
          ui.button('Focus (' + workMin + 'm)', {
            id: 'pomo_mode_work',
            zhText: '专注 (' + workMin + '分)',
            bgRole: phase === 'work' ? 'accent' : 'surface',
            radius: 10,
            padding: 7,
            flex: 1,
            onTap: function () { switchPhase('work'); }
          }),
          ui.button('Break (' + breakMin + 'm)', {
            id: 'pomo_mode_break',
            zhText: '休息 (' + breakMin + '分)',
            bgRole: phase === 'break' ? 'accent' : 'surface',
            radius: 10,
            padding: 7,
            flex: 1,
            onTap: function () { switchPhase('break'); }
          })
        ],
        { gap: 8, align: 'center' }
      ),
      ui.card(
        [
          ui.column(
            [
              ui.stack(
                [
                  ui.canvas({
                    id: 'pomo_ring_canvas',
                    width: 148,
                    height: 148,
                    commands: ringMod.buildPomodoroRingCommands(progress, phase)
                  }),
                  ui.column(
                    [
                      ui.text(ringMod.formatClock(rem), {
                        id: 'pomo_countdown_text',
                        fontSize: 30,
                        fontWeight: 'bold',
                        tabularFigures: true,
                        colorRole: 'primary'
                      }),
                      ui.text(phaseTitle, {
                        zhText: phaseZh,
                        fontSize: 11.5,
                        colorRole: 'secondary'
                      })
                    ],
                    { gap: 2, align: 'center' }
                  )
                ],
                { align: 'center' }
              ),
              ui.row(
                [
                  ui.button(running ? 'Pause' : 'Start', {
                    id: 'pomo_start_pause',
                    zhText: running ? '暂停' : '开始专注',
                    icon: running ? 'pause.fill' : 'play.fill',
                    bgRole: 'accent',
                    radius: 12,
                    padding: 9,
                    flex: 2,
                    onTap: toggleTimer
                  }),
                  ui.button('Reset', {
                    id: 'pomo_reset',
                    zhText: '重置',
                    icon: 'arrow.clockwise',
                    bgRole: 'surface',
                    radius: 12,
                    padding: 9,
                    flex: 1,
                    onTap: resetTimer
                  })
                ],
                { gap: 8, align: 'center' }
              )
            ],
            { gap: 12, align: 'center' }
          )
        ],
        {
          id: 'pomo_timer_card',
          bgRole: 'surface',
          radius: 16,
          padding: 14,
          align: 'stretch'
        }
      ),
      ui.card(
        [
          ui.row(
            [
              ui.icon('checkmark', { fontSize: 14, colorRole: 'ok' }),
              ui.text('Completed Focus Sessions: ' + sessions, {
                id: 'pomo_sessions_label',
                zhText: '已完成番茄数: ' + sessions,
                fontSize: 12.5,
                fontWeight: 'medium',
                colorRole: 'primary',
                flex: 1
              }),
              sessions > 0
                ? ui.button('Clear', {
                    id: 'pomo_clear_sessions',
                    zhText: '清零',
                    fontSize: 11,
                    padding: 5,
                    radius: 8,
                    onTap: clearCompletedSessions
                  })
                : null
            ],
            { gap: 8, align: 'center' }
          )
        ],
        {
          id: 'pomo_stats_card',
          bgRole: 'surface',
          radius: 14,
          padding: 10,
          align: 'stretch'
        }
      )
    ],
    { id: 'pomo_tab_body', gap: 10, align: 'stretch' }
  );

  return {
    surfaces: [],
    dashTabs: [
      {
        id: 'pomodoro_dashtab.tab',
        label: 'Pomodoro',
        zhLabel: '番茄钟',
        root: tabRoot
      }
    ]
  };
};
