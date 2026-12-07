part of 'module_studio.dart';

extension _KitModStudioInspectorTabs on _KitModStudioPageState {
  List<Widget> _buildStructureTab(BuildContext context, KitModSpec d) {
    final zh = kitIsChinese(context);
    final activeRoot = _activeRoot(d);
    final selected = activeRoot.findById(_selectedNodeId) ?? activeRoot;
    final flat = <({KitModNode node, int depth, KitModNode? parent, int index})>[];
    void walk(KitModNode node, int depth, KitModNode? parent, int index) {
      flat.add((node: node, depth: depth, parent: parent, index: index));
      for (var i = 0; i < node.children.length; i++) {
        walk(node.children[i], depth + 1, node, i);
      }
      if (node.popoverContent != null) {
        walk(node.popoverContent!, depth + 1, node, -1);
      }
      if (node.itemTemplate != null) {
        walk(node.itemTemplate!, depth + 1, node, -2);
      }
    }

    walk(activeRoot, 0, null, 0);

    final targetParent = selected.kind.isContainer ? selected : activeRoot;
    void insertNode(KitModNode child) {
      _mutateDraft(
        _replaceActiveRoot(d, (r) => r.insertChild(targetParent.id, child)),
      );
      _selectNode(child.id);
    }

    final atoms = kitModAtoms.all;
    final blocks = <({String label, KitModNode Function() build})>[
      (
        label: zh ? '统计胶囊 (图标+数值)' : 'Stat Pill',
        build: () => KitModNode(
          id: _freshNodeId(KitModNodeKind.row),
          kind: KitModNodeKind.row,
          bgRole: 'pill',
          padding: 8,
          gap: 6,
          align: 'center',
          children: <KitModNode>[
            KitModNode(
              id: _freshNodeId(KitModNodeKind.icon),
              kind: KitModNodeKind.icon,
              icon: 'cpu',
              colorRole: 'accent',
            ),
            KitModNode(
              id: _freshNodeId(KitModNodeKind.text),
              kind: KitModNodeKind.text,
              text: 'CPU {{system.cpu}}%',
              fontWeight: 'semibold',
            ),
          ],
        ),
      ),
      (
        label: zh ? '环形仪表卡片' : 'Ring Card',
        build: () => KitModNode(
          id: _freshNodeId(KitModNodeKind.card),
          kind: KitModNodeKind.card,
          bgRole: 'surface',
          padding: 10,
          radius: 14,
          gap: 6,
          children: <KitModNode>[
            KitModNode(
              id: _freshNodeId(KitModNodeKind.ring),
              kind: KitModNodeKind.ring,
              valueExpr: '{{system.cpu}}',
              text: '{{system.cpu}}%',
              width: 52,
              height: 52,
              colorRole: 'accent',
            ),
          ],
        ),
      ),
      (
        label: zh ? '进度条行' : 'Progress Tile',
        build: () => KitModNode(
          id: _freshNodeId(KitModNodeKind.column),
          kind: KitModNodeKind.column,
          bgRole: 'surface',
          padding: 10,
          radius: 12,
          gap: 6,
          children: <KitModNode>[
            KitModNode(
              id: _freshNodeId(KitModNodeKind.text),
              kind: KitModNodeKind.text,
              text: 'RAM {{system.ram}}%',
              fontSize: 12,
              fontWeight: 'semibold',
            ),
            KitModNode(
              id: _freshNodeId(KitModNodeKind.bar),
              kind: KitModNodeKind.bar,
              valueExpr: '{{system.ram}}',
              colorRole: 'green',
            ),
          ],
        ),
      ),
      (
        label: zh ? '折线图表卡片' : 'Line Chart Card',
        build: () => KitModNode(
          id: _freshNodeId(KitModNodeKind.card),
          kind: KitModNodeKind.card,
          bgRole: 'surface',
          padding: 10,
          radius: 14,
          gap: 6,
          children: <KitModNode>[
            KitModNode(
              id: _freshNodeId(KitModNodeKind.chart),
              kind: KitModNodeKind.chart,
              seriesExpr: 'system.cpuHistory',
              height: 36,
              colorRole: 'accent',
            ),
          ],
        ),
      ),
    ];

    return <Widget>[
      KitSettingsSection(
        title: zh ? '组件层级树' : 'COMPONENT TREE',
        children: <Widget>[
          for (final entry in flat)
            KitSettingsRow(
              label:
                  '${'  ' * entry.depth}${zh ? entry.node.kind.zhLabel : entry.node.kind.label} (${entry.node.id})',
              note: entry.node.atomId.isNotEmpty
                  ? entry.node.atomId
                  : (entry.node.text.isNotEmpty ? entry.node.text : null),
              onTap: () => _selectNode(entry.node.id),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (entry.node.id == _selectedNodeId)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: KitSettingsChip(
                        label: zh ? '当前' : 'Selected',
                        selected: true,
                        onTap: () {},
                      ),
                    ),
                  if (entry.parent != null && entry.index > 0)
                    KitSettingsButton(
                      label: '↑',
                      onTap: () {
                        final parent = entry.parent!;
                        final list = List<KitModNode>.of(parent.children);
                        final item = list.removeAt(entry.index);
                        list.insert(entry.index - 1, item);
                        _mutateDraft(
                          _replaceActiveRoot(
                            d,
                            (r) => r.replaceById(
                              parent.id,
                              (p) => p.copyWith(children: list),
                            ),
                          ),
                        );
                      },
                    ),
                  if (entry.parent != null &&
                      entry.index >= 0 &&
                      entry.index < entry.parent!.children.length - 1) ...<Widget>[
                    const SizedBox(width: 4),
                    KitSettingsButton(
                      label: '↓',
                      onTap: () {
                        final parent = entry.parent!;
                        final list = List<KitModNode>.of(parent.children);
                        final item = list.removeAt(entry.index);
                        list.insert(entry.index + 1, item);
                        _mutateDraft(
                          _replaceActiveRoot(
                            d,
                            (r) => r.replaceById(
                              parent.id,
                              (p) => p.copyWith(children: list),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                  if (entry.node.id != activeRoot.id) ...<Widget>[
                    const SizedBox(width: 6),
                    KitSettingsButton(
                      label: zh ? '删除' : 'Del',
                      onTap: () => _mutateDraft(
                        _replaceActiveRoot(
                          d,
                          (r) => r.removeById(entry.node.id),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
      const SizedBox(height: 16),
      KitSettingsSection(
        title: zh
            ? '+ 添加组件到「${targetParent.id}」'
            : '+ ADD COMPONENT TO "${targetParent.id}"',
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (atoms.isNotEmpty) ...<Widget>[
                  Text(
                    zh ? '原生系统能力组件' : 'Native System Capabilities',
                    style: KitSettingsType.note(context),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      for (final atom in atoms)
                        KitSettingsChip(
                          label: '+ ${zh ? atom.zhLabel : atom.label}',
                          icon: kitModIconForName(atom.icon),
                          selected: false,
                          onTap: () => insertNode(
                            KitModNode(
                              id: _freshNodeId(KitModNodeKind.atom),
                              kind: KitModNodeKind.atom,
                              atomId: atom.id,
                              icon: atom.icon,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                Text(
                  zh ? '常用语义积木' : 'Composed Blocks',
                  style: KitSettingsType.note(context),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (final b in blocks)
                      KitSettingsChip(
                        label: '+ ${b.label}',
                        selected: false,
                        onTap: () => insertNode(b.build()),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  zh ? '基础原语' : 'Primitives',
                  style: KitSettingsType.note(context),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (final kind in KitModNodeKind.values)
                      KitSettingsChip(
                        label: '+ ${zh ? kind.zhLabel : kind.label}',
                        selected: false,
                        onTap: () => insertNode(_defaultNodeFor(kind)),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ];
  }

  List<Widget> _buildJsonTab(BuildContext context, KitModSpec d) {
    final zh = kitIsChinese(context);
    return <Widget>[
      KitSettingsSection(
        title: zh ? '完整 JSON 定义（可分享与版本控制）' : 'FULL DECLARATIVE JSON',
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _MultilineJsonBox(
                  controller: _jsonCtrl,
                  maxLines: 16,
                  hint: '{ "id": "...", "name": "...", "root": { ... } }',
                ),
                if (_jsonError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      _jsonError!,
                      style: KitSettingsType.caption(
                        context,
                        color: const Color(0xffff453a),
                      ),
                    ),
                  ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    KitSettingsButton(
                      label: zh ? '复制 JSON' : 'Copy JSON',
                      icon: Icons.copy_rounded,
                      onTap: () async {
                        await Clipboard.setData(
                          ClipboardData(text: _jsonCtrl.text),
                        );
                        if (mounted) {
                          _rebuild(() {
                            _statusMessage = zh ? '已复制 JSON' : 'JSON copied';
                          });
                        }
                      },
                    ),
                    const SizedBox(width: 8),
                    KitSettingsButton(
                      label: zh ? '从草稿刷新' : 'Sync from Visual',
                      icon: Icons.refresh_rounded,
                      onTap: () => _rebuild(() {
                        _jsonCtrl.text = d.exportJsonString();
                        _jsonError = null;
                      }),
                    ),
                    const Spacer(),
                    KitSettingsButton(
                      label: zh ? '应用 JSON 到画布' : 'Apply JSON',
                      icon: Icons.check_rounded,
                      primary: true,
                      onTap: () {
                        final res = KitModSpec.importJsonString(_jsonCtrl.text);
                        if (res.spec == null) {
                          _rebuild(() => _jsonError = res.error);
                          return;
                        }
                        _jsonError = null;
                        _mutateDraft(res.spec!);
                        _syncControllersFromDraft();
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ];
  }

  List<Widget> _buildDockAppAtomOptions(
    BuildContext context,
    KitModNode node,
    bool zh,
  ) {
    final opts = node.atomOptions;
    void setOpt(String key, Object? value) {
      _mutateSelectedNode(
        (n) => n.copyWith(
          atomOptions: <String, Object?>{...n.atomOptions, key: value},
        ),
      );
    }

    final rows = <Widget>[];
    if (node.atomId != 'dock.app.header') {
      rows.add(
        KitSettingsToggle(
          label: zh ? '显示菜单行图标' : 'Show row icons',
          note: zh
              ? '关闭为 macOS 纯文本对齐样式；开启则显示统一图标。'
              : 'Off matches macOS text-first alignment; on displays row icons.',
          value: opts['showIcons'] == true,
          onChanged: (v) => setOpt('showIcons', v),
        ),
      );
    }
    switch (node.atomId) {
      case 'dock.app.windows':
        rows.addAll(<Widget>[
          KitSettingsToggle(
            label: zh ? '显示行内最小化/关闭按钮' : 'Show inline window buttons',
            value: opts['showInlineActions'] == true,
            onChanged: (v) => setOpt('showInlineActions', v),
          ),
          KitSettingsToggle(
            label: zh ? '显示「打开的窗口」标题' : 'Show section header',
            value: opts['showHeader'] == true,
            onChanged: (v) => setOpt('showHeader', v),
          ),
        ]);
      case 'dock.app.options':
        rows.addAll(<Widget>[
          KitSettingsToggle(
            label: zh ? '扁平展开（不用「选项」子菜单）' : 'Flatten (no Options submenu)',
            value: opts['flat'] == true,
            onChanged: (v) => setOpt('flat', v),
          ),
          if (opts['flat'] != true) ...<Widget>[
            KitSettingsToggle(
              label: zh ? '显示「登录时打开」' : 'Show "Open at Login"',
              value: opts['showAutostart'] != false,
              onChanged: (v) => setOpt('showAutostart', v),
            ),
            KitSettingsToggle(
              label: zh ? '显示「在文件管理器中显示」' : 'Show "Show in File Manager"',
              value: opts['showInFiles'] != false,
              onChanged: (v) => setOpt('showInFiles', v),
            ),
          ],
        ]);
      case 'dock.app.window_ops':
        rows.addAll(<Widget>[
          KitSettingsToggle(
            label: zh ? '显示「显示所有窗口」' : 'Show "Show All Windows"',
            value: opts['showAllWindows'] != false,
            onChanged: (v) => setOpt('showAllWindows', v),
          ),
          KitSettingsToggle(
            label: zh ? '显示「隐藏 / 最小化」' : 'Show "Hide / Minimize"',
            value: opts['showHide'] != false,
            onChanged: (v) => setOpt('showHide', v),
          ),
        ]);
      case 'dock.app.quit':
        final mode = opts['forceQuitMode'] is String
            ? opts['forceQuitMode'] as String
            : 'altSwap';
        rows.add(
          KitSettingsSegmentedRow<String>(
            label: zh ? '强制退出显示方式' : 'Force Quit mode',
            note: zh
                ? 'macOS 默认按住 Alt/Option 时将「退出」实时切换为「强制退出」。'
                : 'macOS swaps Quit to Force Quit while holding Alt/Option.',
            value: mode,
            expanded: true,
            options: <KitSegmentOption<String>>[
              KitSegmentOption<String>(
                value: 'altSwap',
                label: zh ? '按住 Alt 切换' : 'Alt Swap',
              ),
              KitSegmentOption<String>(
                value: 'always',
                label: zh ? '始终显示' : 'Always',
              ),
              KitSegmentOption<String>(
                value: 'hidden',
                label: zh ? '隐藏' : 'Hidden',
              ),
            ],
            onChanged: (v) => setOpt('forceQuitMode', v),
          ),
        );
    }
    return rows;
  }

  List<Widget> _buildSchemaAtomOptions(
    BuildContext context,
    KitModNode node,
    bool zh,
  ) {
    final spec = kitModAtoms.byId(node.atomId);
    if (spec == null || spec.options.isEmpty) return const <Widget>[];
    final opts = node.atomOptions;

    void setOpt(String key, Object? value) {
      _mutateSelectedNode(
        (n) => n.copyWith(
          atomOptions: <String, Object?>{...n.atomOptions, key: value},
        ),
      );
    }

    void unsetOpt(String key) {
      if (!opts.containsKey(key)) return;
      _mutateSelectedNode((n) {
        final next = Map<String, Object?>.of(n.atomOptions)..remove(key);
        return n.copyWith(atomOptions: next);
      });
    }

    final schemaKeys = <String>{for (final o in spec.options) o.key};
    final hasAnyCustom = opts.keys.any(schemaKeys.contains);
    final rows = <Widget>[];

    for (final opt in spec.options) {
      final label = zh ? opt.zhLabel : opt.label;
      final note = zh ? opt.zhNote : opt.note;
      switch (opt.type) {
        case KitModAtomOptionType.toggle:
          final cur = opts.containsKey(opt.key)
              ? opts[opt.key] == true
              : opt.defaultValue == true;
          rows.add(
            KitSettingsToggle(
              label: label,
              note: note.isEmpty ? null : note,
              value: cur,
              onChanged: (v) => setOpt(opt.key, v),
            ),
          );
        case KitModAtomOptionType.choice:
          if (opt.choices.isEmpty) break;
          final cur =
              opts[opt.key]?.toString() ??
              opt.defaultValue?.toString() ??
              opt.choices.first.value;
          if (opt.choices.length <= 4) {
            rows.add(
              KitSettingsSegmentedRow<String>(
                label: label,
                note: note.isEmpty ? null : note,
                value: cur,
                expanded: true,
                options: <KitSegmentOption<String>>[
                  for (final c in opt.choices)
                    KitSegmentOption<String>(
                      value: c.value,
                      label: zh ? c.zhLabel : c.label,
                    ),
                ],
                onChanged: (v) => setOpt(opt.key, v),
              ),
            );
          } else {
            rows.add(
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(label, style: KitSettingsType.rowLabel(context)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: <Widget>[
                        for (final c in opt.choices)
                          KitSettingsChip(
                            label: zh ? c.zhLabel : c.label,
                            selected: cur == c.value,
                            onTap: () => setOpt(opt.key, c.value),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }
        case KitModAtomOptionType.number:
          final rawNum = opts[opt.key];
          final defNum = opt.defaultValue is num
              ? (opt.defaultValue as num).toDouble()
              : opt.min;
          final cur = (rawNum is num ? rawNum.toDouble() : defNum)
              .clamp(opt.min, opt.max)
              .toDouble();
          final integerMode =
              (opt.step - opt.step.roundToDouble()).abs() < 1e-6 &&
              (opt.min - opt.min.roundToDouble()).abs() < 1e-6;
          rows.add(
            KitSettingsSlider(
              label: label,
              note: note.isEmpty ? null : note,
              value: cur,
              min: opt.min,
              max: opt.max,
              step: opt.step,
              text: (v) => integerMode
                  ? '${v.round()}'
                  : KitSettingsSlider.number(v),
              onReset: opts.containsKey(opt.key)
                  ? () => unsetOpt(opt.key)
                  : null,
              resetLabel: zh ? '默认' : 'Default',
              onChanged: (v) =>
                  setOpt(opt.key, integerMode ? v.round() : v),
            ),
          );
        case KitModAtomOptionType.text:
          final cur =
              opts[opt.key]?.toString() ??
              opt.defaultValue?.toString() ??
              '';
          rows.add(
            _AtomTextOptionRow(
              key: ValueKey<String>('${node.id}:${node.atomId}:${opt.key}'),
              label: label,
              value: cur,
              hint: zh ? '留空使用默认文案' : 'Empty uses default',
              applyLabel: zh ? '应用' : 'Set',
              onSubmitted: (v) => v.isEmpty ? unsetOpt(opt.key) : setOpt(opt.key, v),
            ),
          );
      }
    }

    if (hasAnyCustom) {
      rows.add(
        KitSettingsActionRow(
          label: zh ? '恢复此组件全部默认选项' : 'Reset component options',
          trailingText: zh ? '全部重置' : 'Reset All',
          onTap: () => _mutateSelectedNode((n) {
            final next = Map<String, Object?>.of(n.atomOptions)
              ..removeWhere((k, _) => schemaKeys.contains(k));
            return n.copyWith(atomOptions: next);
          }),
        ),
      );
    }
    return rows;
  }

  List<KitModNode> _pathToNode(KitModNode root, String targetId) {
    if (root.id == targetId) return <KitModNode>[root];
    for (final c in root.children) {
      final sub = _pathToNode(c, targetId);
      if (sub.isNotEmpty) return <KitModNode>[root, ...sub];
    }
    if (root.popoverContent != null) {
      final sub = _pathToNode(root.popoverContent!, targetId);
      if (sub.isNotEmpty) return <KitModNode>[root, ...sub];
    }
    if (root.itemTemplate != null) {
      final sub = _pathToNode(root.itemTemplate!, targetId);
      if (sub.isNotEmpty) return <KitModNode>[root, ...sub];
    }
    return const <KitModNode>[];
  }

  static const List<String> _commonIcons = <String>[
    'sparkles',
    'cpu',
    'battery.full',
    'play.fill',
    'clock',
    'timer',
    'wifi',
    'bluetooth',
    'speaker.wave.3.fill',
    'sun.max.fill',
    'moon.fill',
    'terminal',
    'bolt.fill',
    'flame.fill',
    'camera',
    'paintbrush',
    'globe',
    'star.fill',
  ];
}
