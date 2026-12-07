import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'studio_action_sandbox.dart';
import 'studio_databus_helpers.dart';

/// Live DataBus JSON Inspector & Action Sandbox Console tab (`DataBus / 调试`)
/// inside `KitModStudioPage`.
class StudioDatabusInspectorTab extends StatefulWidget {
  const StudioDatabusInspectorTab({this.onInsertPath, super.key});

  /// Optional callback invoked when the user taps a dotted path chip.
  final ValueChanged<String>? onInsertPath;

  @override
  State<StudioDatabusInspectorTab> createState() =>
      _StudioDatabusInspectorTabState();
}

class _StudioDatabusInspectorTabState extends State<StudioDatabusInspectorTab> {
  static const List<String> _topics = <String>[
    'all',
    'time',
    'media',
    'lyrics',
    'audio',
    'network',
    'bluetooth',
    'battery',
    'power',
    'workspaces',
    'windows',
    'notifications',
    'tray',
    'weather',
    'telemetry',
    'clipboard',
    'palette',
    'scripts',
    'script',
  ];

  final TextEditingController _pathSearchCtrl = TextEditingController();
  String _selectedTopic = 'all';
  bool _paused = false;
  bool _includeSeconds = false;
  ShellBusSubscription? _busSub;
  Map<String, Object?> _frozenPayload = const <String, Object?>{};
  String? _copiedPathNote;

  @override
  void initState() {
    super.initState();
    _resubscribe();
  }

  @override
  void dispose() {
    _busSub?.cancel();
    _busSub = null;
    _pathSearchCtrl.dispose();
    super.dispose();
  }

  void _onBusUpdate() {
    if (!_paused && mounted) setState(() {});
  }

  void _resubscribe() {
    _busSub?.cancel();
    _busSub = null;
    if (_paused) return;
    _busSub = shellDataBus.subscribe(
      _selectedTopic == 'all' ? const <String>['*'] : <String>[_selectedTopic],
      _onBusUpdate,
      includeSeconds: _includeSeconds,
    );
  }

  void _togglePause() {
    setState(() {
      if (!_paused) {
        _frozenPayload = _readCurrentPayload();
        _paused = true;
      } else {
        _paused = false;
      }
      _resubscribe();
    });
  }

  Map<String, Object?> _readCurrentPayload() {
    final snap = shellDataBus.snapshot();
    if (_selectedTopic == 'all') return snap;
    final entry = snap[_selectedTopic];
    if (entry is Map<String, Object?>) return entry;
    if (entry is Map) {
      return <String, Object?>{
        for (final e in entry.entries)
          if (e.key is String) e.key as String: e.value,
      };
    }
    return shellDataBus.readTopic(_selectedTopic);
  }

  Future<void> _copyPath(String path, bool zh) async {
    await Clipboard.setData(ClipboardData(text: path));
    widget.onInsertPath?.call(path);
    if (mounted) {
      setState(() {
        _copiedPathNote = zh
            ? '已复制路径 `$path` (可用于 {{$path}} 或 bus.get)'
            : 'Copied path `$path` (use in {{$path}} or bus.get)';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _buildBusInspector(context, zh),
        const StudioActionSandboxSection(),
      ],
    );
  }

  Widget _buildBusInspector(BuildContext context, bool zh) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final payload = _paused ? _frozenPayload : _readCurrentPayload();
    final paths = extractDataBusDottedPaths(
      payload,
      _pathSearchCtrl.text,
      prefix: _selectedTopic == 'all' ? '' : _selectedTopic,
    );
    final jsonPretty = formatDataBusJson(payload);

    return KitSettingsSection(
      title: zh ? '实时 DataBus 状态监视器' : 'LIVE DATABUS JSON INSPECTOR',
      note: zh
          ? '订阅 ShellDataBus 实时主题并一键复制字段路径（如 media.title），粘贴到 valueExpr 或 JS bus.get(...)。'
          : 'Subscribe live ShellDataBus topics, inspect JSON state, and copy dotted paths for valueExpr or JS scripts.',
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  KitSettingsButton(
                    label: _paused
                        ? (zh ? '恢复实时流' : 'Resume Stream')
                        : (zh ? '暂停采样' : 'Pause Stream'),
                    icon: _paused
                        ? Icons.play_arrow_rounded
                        : Icons.pause_rounded,
                    primary: !_paused,
                    onTap: _togglePause,
                  ),
                  KitSettingsChip(
                    label: zh ? '每秒时钟刷新' : '1s Tick',
                    icon: Icons.timer_outlined,
                    selected: _includeSeconds,
                    onTap: () => setState(() {
                      _includeSeconds = !_includeSeconds;
                      _resubscribe();
                    }),
                  ),
                  KitSettingsButton(
                    label: zh ? '复制 JSON' : 'Copy JSON',
                    icon: Icons.copy_rounded,
                    onTap: () async {
                      await Clipboard.setData(ClipboardData(text: jsonPretty));
                      if (mounted) {
                        setState(() {
                          _copiedPathNote = zh
                              ? '已复制当前主题 JSON'
                              : 'Copied current topic JSON';
                        });
                      }
                    },
                  ),
                  SizedBox(
                    width: 210,
                    child: KitSettingsTextField(
                      controller: _pathSearchCtrl,
                      autofocus: false,
                      maxLength: 60,
                      hint: zh ? '搜索字段路径 (如 media.title)' : 'Filter paths...',
                      onSubmitted: () => setState(() {}),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  for (final topic in _topics)
                    KitSettingsChip(
                      label: topic == 'all' ? (zh ? '全部 (*)' : 'all (*)') : topic,
                      selected: _selectedTopic == topic,
                      onTap: () => setState(() {
                        _selectedTopic = topic;
                        _resubscribe();
                        if (_paused) _frozenPayload = _readCurrentPayload();
                      }),
                    ),
                ],
              ),
              if (paths.isNotEmpty) ...<Widget>[
                const SizedBox(height: 10),
                Text(
                  zh ? '点击路径直接复制 (Copy Path):' : 'Click any path to copy:',
                  style: KitSettingsType.note(context),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final p in paths.take(24))
                      KitSettingsChip(
                        label: p,
                        icon: Icons.copy_rounded,
                        selected: false,
                        onTap: () => _copyPath(p, zh),
                      ),
                  ],
                ),
              ],
              if (_copiedPathNote != null) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  _copiedPathNote!,
                  style: KitSettingsType.note(context, color: accent),
                ),
              ],
              const SizedBox(height: 10),
              Container(
                constraints: const BoxConstraints(minHeight: 120, maxHeight: 240),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: theme.colors.textPrimary.withValues(
                    alpha: theme.brightness == Brightness.dark ? 0.08 : 0.045,
                  ),
                  borderRadius: BorderRadius.circular(style.corner(10)),
                  border: Border.all(
                    color: theme.colors.textPrimary.withValues(alpha: 0.12),
                  ),
                ),
                child: SingleChildScrollView(
                  child: Text(
                    jsonPretty,
                    style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontFamilyFallback: const <String>['monospace'],
                      fontSize: 11,
                      height: 1.38,
                      color: theme.colors.textPrimary,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
