import 'dart:async';
import 'dart:io';

import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_services/detached_run.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

/// Card inside `shell.extensions#packs` listing compiled native Dart extensions
/// and registered `.frag` shader asset slots, plus one-click skeleton scaffold
/// and `denial-plugins apply` rebuild actions.
class StudioNativeExtensionsCard extends StatefulWidget {
  const StudioNativeExtensionsCard({super.key});

  @override
  State<StudioNativeExtensionsCard> createState() =>
      _StudioNativeExtensionsCardState();
}

class _StudioNativeExtensionsCardState
    extends State<StudioNativeExtensionsCard> {
  bool _busy = false;
  String? _status;

  @override
  void initState() {
    super.initState();
    shellNativeExtensions.addListener(_changed);
  }

  @override
  void dispose() {
    shellNativeExtensions.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Directory? _nativePacksDir() {
    final root = shellScriptManager.rootDirectory;
    if (root == null) return null;
    return Directory('${root.path}/native_packs');
  }

  Future<void> _scaffoldSample(bool zh) async {
    if (_busy) return;
    final dir = _nativePacksDir();
    if (dir == null) {
      setState(() {
        _status = zh ? '未找到插件配置目录' : 'Plugin config directory unavailable';
      });
      return;
    }
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      final stamp = DateTime.now().millisecondsSinceEpoch % 10000;
      final created = await scaffoldNativeExtensionPack(
        parentDir: dir,
        packId: 'native_pack_$stamp',
        displayName: 'Native Pack $stamp',
      );
      if (!mounted) return;
      setState(() {
        _status = zh
            ? '已生成原生扩展骨架：${created.path}'
            : 'Scaffolded native pack at: ${created.path}';
      });
    } on Object catch (err) {
      if (!mounted) return;
      setState(() {
        _status = zh ? '生成骨架失败：$err' : 'Scaffold failed: $err';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _triggerRebuild(bool zh) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _status = zh
          ? '正在调用 denial-plugins apply 编译重载...'
          : 'Running denial-plugins apply...';
    });
    try {
      final res = await runDetached(
        'denial-plugins',
        const <String>['apply'],
        timeout: const Duration(seconds: 120),
      );
      if (!mounted) return;
      setState(() {
        _status = res.exitCode == 0
            ? (zh ? '编译并重载成功' : 'Recompiled and applied successfully')
            : (zh
                  ? '编译退出码 ${res.exitCode}，请查看终端日志'
                  : 'Rebuild exited with code ${res.exitCode}');
      });
    } on Object catch (err) {
      if (!mounted) return;
      setState(() {
        _status = zh ? '无法启动编译：$err' : 'Failed to invoke rebuild: $err';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final exts = shellNativeExtensions.extensions;
    final shaders = shellNativeExtensions.shaderAssets;

    return KitSettingsSection(
      title: zh ? '编译期原生扩展与着色器' : 'Compiled Native Extensions & Shaders',
      note: zh
          ? '支持原生 Flutter Widget、自定义 .frag 着色器与 Preset/Look 扩展包，运行 sync_native_packs.dart 后通过 denial-plugins apply 生效。'
          : 'Supports native Flutter Widgets, custom .frag shaders, and Preset/Look packs compiled into the shell via sync_native_packs.dart and denial-plugins apply.',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          KitSettingsButton(
            label: zh ? '生成扩展骨架' : 'New Dart Pack',
            icon: Icons.add_box_outlined,
            onTap: _busy ? null : () => unawaited(_scaffoldSample(zh)),
          ),
          const SizedBox(width: 8),
          KitSettingsButton(
            label: zh ? '编译并重载' : 'Rebuild & Apply',
            icon: Icons.build_rounded,
            onTap: _busy ? null : () => unawaited(_triggerRebuild(zh)),
          ),
        ],
      ),
      children: <Widget>[
        if (exts.isEmpty)
          Padding(
            padding: const EdgeInsets.all(14),
            child: Text(
              zh
                  ? '当前未编入外部原生 Dart 扩展包（已注册着色器槽位：${shaders.length}）。'
                  : 'No external compiled Dart extensions loaded (registered shader slots: ${shaders.length}).',
              style: KitSettingsType.note(context),
            ),
          )
        else
          for (final ext in exts)
            KitSettingsRow(
              label: '${ext.name} (${ext.id})',
              note: zh
                  ? '版本 ${ext.version}，优先级 ${ext.priority}，着色器 ${ext.shaderAssets.length} 个'
                  : 'v${ext.version}, priority ${ext.priority}, ${ext.shaderAssets.length} shader(s)',
              trailing: KitSettingsStatusPill(
                label: zh ? '已编入' : 'Compiled',
              ),
            ),
        if (_status != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: Text(_status!, style: KitSettingsType.note(context)),
          ),
      ],
    );
  }
}
