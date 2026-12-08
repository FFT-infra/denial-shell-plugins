import 'dart:async';
import 'dart:io';

import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_store.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_services/detached_run.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

/// Card inside `shell.extensions#packs` listing compiled native Dart extensions
/// and registered `.frag` shader asset slots, plus one-click skeleton scaffold
/// into the active plugin repo's `native_packs/` and `sync + denial-plugins apply`.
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

  Directory? _resolveRepoRoot() {
    final stored = kitStore.read()['nativePacksRepoRoot']?.toString().trim();
    if (stored != null && stored.isNotEmpty) {
      final d = Directory(stored);
      if (File('${d.path}/plugins/denial_shell/pubspec.yaml').existsSync()) {
        return d;
      }
    }
    final home = Platform.environment['HOME']?.trim() ?? '';
    final candidates = <String>[
      if (home.isNotEmpty) '$home/denial-shell-plugins',
      if (home.isNotEmpty) '$home/workspace/denial-shell-plugins',
      Directory.current.path,
    ];
    for (final path in candidates) {
      if (File('$path/plugins/denial_shell/pubspec.yaml').existsSync()) {
        return Directory(path);
      }
    }
    return null;
  }

  Future<void> _scaffoldSample(bool zh) async {
    if (_busy) return;
    final repoRoot = _resolveRepoRoot();
    if (repoRoot == null) {
      setState(() {
        _status = zh
            ? '未找到 denial_shell 源码目录（请在 kitStore 配置 nativePacksRepoRoot 或检出到 ~/denial-shell-plugins）'
            : 'denial_shell repo root not found (set nativePacksRepoRoot or checkout ~/denial-shell-plugins)';
      });
      return;
    }
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      final stamp = DateTime.now().millisecondsSinceEpoch % 10000;
      final packsDir = Directory('${repoRoot.path}/native_packs');
      final created = await scaffoldNativeExtensionPack(
        parentDir: packsDir,
        packId: 'native_pack_$stamp',
        displayName: 'Native Pack $stamp',
        packagesBaseDir: Directory('${repoRoot.path}/packages'),
      );
      if (!mounted) return;
      setState(() {
        _status = zh
            ? '已在仓库生成原生扩展骨架：${created.path}'
            : 'Scaffolded native pack in repo: ${created.path}';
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
    final repoRoot = _resolveRepoRoot();
    setState(() {
      _busy = true;
      _status = zh
          ? '正在同步 native_packs 并调用 denial-plugins apply...'
          : 'Syncing native_packs and running denial-plugins apply...';
    });
    try {
      if (repoRoot != null) {
        final syncTool = File('${repoRoot.path}/tools/sync_native_packs.dart');
        if (await syncTool.exists()) {
          final syncRes = await runDetached(
            'dart',
            <String>[syncTool.path, '--repo', repoRoot.path],
            timeout: const Duration(seconds: 20),
          );
          if (syncRes.exitCode != 0) {
            if (!mounted) return;
            setState(() {
              _status = zh
                  ? '同步原生扩展失败 (exit ${syncRes.exitCode})'
                  : 'sync_native_packs failed (exit ${syncRes.exitCode})';
            });
            return;
          }
        }
      }
      final res = await runDetached(
        'denial-plugins',
        const <String>['apply'],
        timeout: const Duration(seconds: 120),
      );
      if (!mounted) return;
      setState(() {
        _status = res.exitCode == 0
            ? (zh ? '同步、编译并重载成功' : 'Synced, recompiled, and applied')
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
          ? '支持原生 Flutter Widget、自定义 .frag 着色器与 Preset/Look 扩展包，自动同步 pubspec 与注册代码后通过 denial-plugins apply 生效。'
          : 'Supports native Flutter Widgets, custom .frag shaders, and Preset/Look packs synced into pubspec and compiled via denial-plugins apply.',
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
            label: zh ? '同步并编译重载' : 'Sync & Apply',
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
