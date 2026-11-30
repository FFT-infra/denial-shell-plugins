import 'package:denial_topbar/src/productivity_widgets_data.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError(message);
}

void main() {
  // Todo roundtrip.
  final todos = <TodoItem>[
    const TodoItem(id: '1', text: 'Ship Wave 5', done: false, priority: 2),
    const TodoItem(id: '2', text: 'Verify on tablet', done: true),
  ];
  final todosDecoded = TodoItem.listFromJson(TodoItem.listToJson(todos));
  _expect(todosDecoded.length == 2, 'todo count');
  _expect(todosDecoded.first.priority == 2 && !todosDecoded.first.done, 'todo fields');
  _expect(todosDecoded.last.done, 'todo done preserved');

  // Countdown formatting & roundtrip.
  final now = DateTime.utc(2026, 11, 29, 12, 0);
  _expect(
    formatCountdownRemaining(now, DateTime.utc(2026, 12, 1, 15, 0)) == '2d 3h',
    'days + hours format',
  );
  _expect(
    formatCountdownRemaining(
          now,
          DateTime.utc(2026, 12, 1, 15, 0),
          showHours: false,
        ) ==
        '2d',
    'days only format',
  );
  _expect(
    formatCountdownRemaining(now, DateTime.utc(2026, 11, 29, 10, 0)) == 'Done',
    'past date reports Done',
  );

  // Tally counter roundtrip & clamp.
  final tallies = TallyCounter.listFromJson(
    TallyCounter.listToJson(const <TallyCounter>[
      TallyCounter(id: 'water', label: 'Water', count: 5, goal: 8),
    ]),
  );
  _expect(tallies.length == 1 && tallies.first.count == 5, 'tally roundtrip');
  _expect((tallies.first.progress - 0.625).abs() < 1e-6, 'tally progress');

  // VPN interface classification & Tailscale JSON parsing.
  final tunnels = classifyVpnInterfaces(const <String>[
    'lo',
    'wlp1s0',
    'tailscale0',
    'wg0',
    'Mihomo',
  ]);
  _expect(tunnels.length == 3, 'classifies 3 tunnel interfaces');
  _expect(tunnels[0].kind == VpnKind.tailscale, 'tailscale0 kind');
  _expect(tunnels[1].kind == VpnKind.wireguard, 'wg0 kind');
  _expect(tunnels[2].kind == VpnKind.proxy, 'Mihomo kind');

  final ts = parseTailscaleStatusJson('''
  {
    "BackendState": "Running",
    "Self": {"HostName": "workstation", "TailscaleIPs": ["100.64.0.1"]},
    "ExitNodeStatus": {"Online": true, "TailscaleIPs": ["100.64.0.2"]}
  }
  ''');
  _expect(ts != null && ts.active, 'tailscale active parsed');
  _expect(ts!.ip == '100.64.0.1', 'tailscale ip parsed');
  _expect(ts.exitNode == '100.64.0.2', 'exit node parsed');
}
