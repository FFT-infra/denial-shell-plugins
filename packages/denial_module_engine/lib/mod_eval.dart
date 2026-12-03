/// Pure-Dart template, boolean, number, series, and list expression evaluator.
library;

/// Resolves a dotted binding path (e.g. `battery.percent` or `state.count`)
/// against [context].
Object? lookupKitModPath(String path, Map<String, Object?> context) {
  final parts = path.trim().split('.');
  Object? current = context;
  for (final part in parts) {
    if (part.isEmpty) continue;
    if (current is Map && current.containsKey(part)) {
      current = current[part];
    } else if (current is List) {
      final index = int.tryParse(part);
      if (index == null || index < 0 || index >= current.length) return null;
      current = current[index];
    } else {
      return null;
    }
  }
  return current;
}

final RegExp _templatePattern = RegExp(r'\{\{([^}]+)\}\}');

/// Interpolates `{{path}}` placeholders (with optional pipes such as
/// `| round`, `| upper`, `| lower`, `| trim`, `| default:<fallback>`) inside
/// [template] against [context].
String evalKitModTemplate(String template, Map<String, Object?> context) {
  if (!template.contains('{{')) return template;
  return template.replaceAllMapped(_templatePattern, (m) {
    final segments = m.group(1)!.split('|');
    Object? val = lookupKitModPath(segments.first.trim(), context);
    for (var i = 1; i < segments.length; i++) {
      final pipe = segments[i].trim();
      if (pipe == 'round') {
        final num? n = val is num ? val : num.tryParse('${val ?? ''}');
        if (n != null && n.isFinite) val = n.round();
      } else if (pipe == 'upper') {
        val = '${val ?? ''}'.toUpperCase();
      } else if (pipe == 'lower') {
        val = '${val ?? ''}'.toLowerCase();
      } else if (pipe == 'trim') {
        val = '${val ?? ''}'.trim();
      } else if (pipe.startsWith('default:')) {
        final textVal = val == null ? '' : '$val'.trim();
        if (textVal.isEmpty) val = pipe.substring('default:'.length);
      }
    }
    if (val == null) return '';
    if (val is double) {
      return val == val.roundToDouble()
          ? val.round().toString()
          : val.toStringAsFixed(1);
    }
    return val.toString();
  });
}

/// Evaluates [expr] (a literal number or `{{path}}` / dotted path) as a double.
double evalKitModNumber(String? expr, Map<String, Object?> context) {
  if (expr == null || expr.trim().isEmpty) return 0;
  final trimmed = expr.trim();
  final direct = double.tryParse(trimmed);
  if (direct != null) return direct;
  final interpolated = _templatePattern.hasMatch(trimmed)
      ? evalKitModTemplate(trimmed, context)
      : '${lookupKitModPath(trimmed, context) ?? ''}';
  final numMatch = RegExp(r'-?\d+(?:\.\d+)?').firstMatch(interpolated);
  return numMatch == null ? 0 : (double.tryParse(numMatch.group(0)!) ?? 0);
}

/// Evaluates a simple visibility / toggle boolean condition expression.
/// Supports negation `!path` and comparisons (`>=`, `<=`, `!=`, `==`, `>`, `<`).
bool evalKitModBool(String? expr, Map<String, Object?> context) {
  if (expr == null || expr.trim().isEmpty) return true;
  final raw = expr.trim();
  if (raw == 'true') return true;
  if (raw == 'false') return false;
  if (raw.startsWith('!')) {
    return !evalKitModBool(raw.substring(1), context);
  }
  final clean = raw.replaceAll('{{', '').replaceAll('}}', '').trim();
  for (final op in const <String>['>=', '<=', '!=', '==', '>', '<']) {
    final idx = clean.indexOf(op);
    if (idx <= 0) continue;
    final leftExpr = clean.substring(0, idx).trim();
    final rightRaw = clean.substring(idx + op.length).trim();
    final rightNum = double.tryParse(rightRaw);
    if (rightNum != null) {
      final leftNum = evalKitModNumber(leftExpr, context);
      return switch (op) {
        '>=' => leftNum >= rightNum,
        '<=' => leftNum <= rightNum,
        '>' => leftNum > rightNum,
        '<' => leftNum < rightNum,
        '!=' => leftNum != rightNum,
        _ => leftNum == rightNum,
      };
    }
    final leftStr = '${lookupKitModPath(leftExpr, context) ?? ''}'.trim();
    final unquoted = rightRaw.replaceAll('"', '').replaceAll("'", '');
    if (op == '==') return leftStr == unquoted;
    if (op == '!=') return leftStr != unquoted;
  }
  final val = lookupKitModPath(clean, context);
  if (val is bool) return val;
  if (val is num) return val != 0;
  if (val is String) {
    return val.isNotEmpty && val != 'false' && val != '0';
  }
  if (val is List) return val.isNotEmpty;
  return val != null;
}

/// Extracts a list of numeric series points for `chart` nodes or generic lists.
List<double> evalKitModSeries(String? expr, Map<String, Object?> context) {
  if (expr == null || expr.trim().isEmpty) return const <double>[];
  final clean = expr.trim().replaceAll('{{', '').replaceAll('}}', '').trim();
  final raw = lookupKitModPath(clean, context);
  if (raw is List) {
    return <double>[
      for (final item in raw)
        if (item is num && item.isFinite) item.toDouble(),
    ];
  }
  return const <double>[];
}

/// Evaluates an iterable list for `list` nodes.
List<Object?> evalKitModList(String? expr, Map<String, Object?> context) {
  if (expr == null || expr.trim().isEmpty) return const <Object?>[];
  final clean = expr.trim().replaceAll('{{', '').replaceAll('}}', '').trim();
  final raw = lookupKitModPath(clean, context);
  if (raw is List) return raw.cast<Object?>();
  return const <Object?>[];
}

/// Catalog of grouped point-and-click system telemetry bindings for the editor.
const List<({String group, String zhGroup, List<({String path, String label, String zhLabel, String sample})> items})>
kitModBuiltinBindings =
    <({String group, String zhGroup, List<({String path, String label, String zhLabel, String sample})> items})>[
      (
        group: 'Time & Date',
        zhGroup: '时间与日期',
        items: <({String path, String label, String zhLabel, String sample})>[
          (path: 'time.hhmm', label: 'Time (HH:MM)', zhLabel: '时间 (HH:MM)', sample: '16:20'),
          (path: 'time.weekday', label: 'Weekday', zhLabel: '星期', sample: 'Sunday'),
          (path: 'time.day', label: 'Day of Month', zhLabel: '日期数字', sample: '29'),
          (path: 'time.monthYear', label: 'Month & Year', zhLabel: '年月', sample: 'Nov 2026'),
        ],
      ),
      (
        group: 'Battery',
        zhGroup: '电池电量',
        items: <({String path, String label, String zhLabel, String sample})>[
          (path: 'battery.percent', label: 'Battery %', zhLabel: '电量百分比', sample: '82'),
          (path: 'battery.status', label: 'Battery Status', zhLabel: '充放电状态', sample: 'Charging'),
        ],
      ),
      (
        group: 'System Vitals',
        zhGroup: '系统监测',
        items: <({String path, String label, String zhLabel, String sample})>[
          (path: 'system.cpu', label: 'CPU %', zhLabel: 'CPU 占用', sample: '24'),
          (path: 'system.ram', label: 'Memory %', zhLabel: '内存占用', sample: '48'),
          (path: 'system.temp', label: 'Temperature °C', zhLabel: '温度 °C', sample: '46'),
          (path: 'system.netRx', label: 'Download Speed', zhLabel: '下行网速', sample: '2.4 MB/s'),
          (path: 'system.cpuHistory', label: 'CPU History Series', zhLabel: 'CPU 历史曲线', sample: '[18,22,29,24]'),
        ],
      ),
      (
        group: 'Audio & Display',
        zhGroup: '音量与亮度',
        items: <({String path, String label, String zhLabel, String sample})>[
          (path: 'audio.volume', label: 'Volume %', zhLabel: '音量百分比', sample: '65'),
          (path: 'display.brightness', label: 'Brightness %', zhLabel: '屏幕亮度百分比', sample: '70'),
        ],
      ),
      (
        group: 'Connectivity & Status',
        zhGroup: '网络与通知',
        items: <({String path, String label, String zhLabel, String sample})>[
          (path: 'wifi.ssid', label: 'Wi-Fi SSID', zhLabel: 'Wi-Fi 名称', sample: 'Home-5G'),
          (path: 'bluetooth.summary', label: 'Bluetooth Summary', zhLabel: '蓝牙连接概况', sample: '2 devices'),
          (path: 'notifications.unread', label: 'Unread Notifications', zhLabel: '未读通知数', sample: '3'),
          (path: 'notifications.dnd', label: 'Focus / DND Active', zhLabel: '专注模式状态', sample: 'false'),
          (path: 'workspaces.active', label: 'Active Workspace', zhLabel: '当前工作区', sample: '1'),
        ],
      ),
      (
        group: 'Media Player',
        zhGroup: '媒体播放',
        items: <({String path, String label, String zhLabel, String sample})>[
          (path: 'media.title', label: 'Track Title', zhLabel: '曲目标题', sample: 'Midnight City'),
          (path: 'media.artist', label: 'Artist', zhLabel: '歌手/艺术家', sample: 'M83'),
          (path: 'media.progress', label: 'Track Progress %', zhLabel: '播放进度 %', sample: '42'),
          (path: 'media.playing', label: 'Is Playing', zhLabel: '是否正在播放', sample: 'true'),
        ],
      ),
      (
        group: 'Custom Source & State',
        zhGroup: '外部源与本地状态',
        items: <({String path, String label, String zhLabel, String sample})>[
          (path: 'source.text', label: 'Command / HTTP Text', zhLabel: '命令或接口文本输出', sample: 'OK'),
          (path: 'source.percentage', label: 'Command / HTTP %', zhLabel: '命令或接口百分比', sample: '64'),
          (path: 'source.tooltip', label: 'Command Tooltip', zhLabel: '命令提示说明', sample: 'Up 3h'),
          (path: 'state.count', label: 'Local Counter (state.count)', zhLabel: '本地计数器', sample: '5'),
          (path: 'state.active', label: 'Local Switch (state.active)', zhLabel: '本地开关状态', sample: 'true'),
        ],
      ),
    ];

/// Realistic sample telemetry used both for Module Studio live preview when
/// "Mock Data" is turned on and for offline schema tests.
const Map<String, Object?> kitModSampleContext = <String, Object?>{
  'time': <String, Object?>{
    'hhmm': '16:20',
    'weekday': 'Sunday',
    'day': '29',
    'monthYear': 'Nov 2026',
  },
  'battery': <String, Object?>{'percent': 76, 'status': 'Discharging'},
  'system': <String, Object?>{
    'cpu': 28,
    'ram': 52,
    'temp': 44,
    'netRx': '1.8 MB/s',
    'cpuHistory': <double>[18, 25, 22, 34, 30, 26, 28, 36, 31, 28],
  },
  'audio': <String, Object?>{'volume': 64},
  'display': <String, Object?>{'brightness': 72},
  'wifi': <String, Object?>{'ssid': 'Studio-5G'},
  'bluetooth': <String, Object?>{'summary': 'AirPods Pro'},
  'notifications': <String, Object?>{'unread': 2, 'dnd': false},
  'workspaces': <String, Object?>{'active': 1},
  'media': <String, Object?>{
    'title': 'Midnight City',
    'artist': 'M83',
    'progress': 46,
    'playing': true,
  },
  'source': <String, Object?>{
    'text': '24 °C · Clear',
    'percentage': 68,
    'tooltip': 'Updated just now',
  },
  'state': <String, Object?>{'count': 3, 'active': true},
  'app': <String, Object?>{
    'id': 'org.denial.Terminal',
    'name': 'Terminal',
    'running': true,
    'pinned': true,
    'windowCount': 2,
    'allMinimized': false,
    'altPressed': false,
  },
};

