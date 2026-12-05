part of 'module_studio.dart';

extension _KitModStudioInspector on _KitModStudioPageState {
  List<Widget> _buildQuickTab(
    BuildContext context,
    KitModSpec d,
    KitModNode node,
  ) {
    final zh = kitIsChinese(context);
    final selectedAction = node.onTap;
    final atoms = kitModAtoms.all;
    return <Widget>[
      KitSettingsSection(
        title: zh ? '模块基本信息与投放位置' : 'MODULE IDENTITY & SURFACES',
        children: <Widget>[
          KitSettingsRow(
            label: zh ? '名称' : 'Name',
            trailing: SizedBox(
              width: 240,
              child: KitSettingsTextField(
                controller: _nameCtrl,
                autofocus: false,
                hint: zh ? '输入模块名称' : 'Module title',
                onSubmitted: () => _mutateDraft(
                  d.copyWith(name: _nameCtrl.text.trim().isEmpty ? d.name : _nameCtrl.text.trim()),
                ),
              ),
            ),
          ),
          KitSettingsRow(
            label: zh ? '简介' : 'Description',
            trailing: SizedBox(
              width: 240,
              child: KitSettingsTextField(
                controller: _descCtrl,
                autofocus: false,
                maxLength: 80,
                hint: zh ? '可选说明' : 'Optional description',
                onSubmitted: () => _mutateDraft(
                  d.copyWith(description: _descCtrl.text.trim()),
                ),
              ),
            ),
          ),
          KitSettingsRow(
            label: zh ? '允许放置的位置' : 'Target Surfaces',
            trailing: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final h in KitModHost.values)
                  KitSettingsChip(
                    label: zh ? h.zhLabel : h.label,
                    selected: d.hosts.contains(h),
                    onTap: () {
                      final next = Set<KitModHost>.of(d.hosts);
                      if (next.contains(h) && next.length > 1) {
                        next.remove(h);
                      } else {
                        next.add(h);
                      }
                      _mutateDraft(d.copyWith(hosts: next));
                    },
                  ),
              ],
            ),
          ),
          if (d.hosts.contains(KitModHost.controlCenter))
            KitSettingsSegmentedRow<KitTileSize>(
              label: zh ? '控制中心默认尺寸' : 'Control Centre Size',
              value: d.tileSize,
              options: <KitSegmentOption<KitTileSize>>[
                for (final sz in KitTileSize.values)
                  KitSegmentOption(value: sz, label: sz.code),
              ],
              onChanged: (sz) => _mutateDraft(d.copyWith(tileSize: sz)),
            ),
          if (d.hosts.contains(KitModHost.widget))
            KitSettingsSegmentedRow<KitWidgetSize>(
              label: zh ? '小组件默认尺寸' : 'Widget Size',
              value: d.widgetSize,
              options: <KitSegmentOption<KitWidgetSize>>[
                KitSegmentOption(
                  value: KitWidgetSize.small,
                  label: zh ? '小 (2x2)' : 'Small',
                ),
                KitSegmentOption(
                  value: KitWidgetSize.medium,
                  label: zh ? '中 (4x2)' : 'Medium',
                ),
                KitSegmentOption(
                  value: KitWidgetSize.large,
                  label: zh ? '大 (4x4)' : 'Large',
                ),
              ],
              onChanged: (sz) => _mutateDraft(d.copyWith(widgetSize: sz)),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  zh ? '代表图标' : 'Module Icon',
                  style: KitSettingsType.rowLabel(context),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final iconName in _commonIcons)
                      KitSettingsChip(
                        label: '',
                        icon: kitModIconForName(iconName),
                        selected: d.icon == iconName,
                        onTap: () => _mutateDraft(d.copyWith(icon: iconName)),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 16),

      // Selected Node Inspector
      KitSettingsSection(
        title: zh
            ? '当前选中组件：${node.kind.zhLabel} (${node.id})'
            : 'SELECTED NODE: ${node.kind.label} (${node.id})',
        children: <Widget>[
          if (node.kind == KitModNodeKind.atom)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    zh
                        ? '原生系统能力组件 (${node.atomId})'
                        : 'Native Capability Component (${node.atomId})',
                    style: KitSettingsType.rowLabel(context),
                  ),
                  const SizedBox(height: 8),
                  if (atoms.isNotEmpty)
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: <Widget>[
                        for (final atom in atoms)
                          KitSettingsChip(
                            label: zh ? atom.zhLabel : atom.label,
                            icon: kitModIconForName(atom.icon),
                            selected: node.atomId == atom.id,
                            onTap: () => _mutateSelectedNode(
                              (n) => n.copyWith(
                                atomId: atom.id,
                                icon: atom.icon,
                              ),
                            ),
                          ),
                      ],
                    )
                  else
                    Text(
                      zh
                          ? '当前标识: ${node.atomId}'
                          : 'Registered atom ID: ${node.atomId}',
                      style: KitSettingsType.note(context),
                    ),
                ],
              ),
            ),
          if (node.kind == KitModNodeKind.atom &&
              node.atomId.startsWith('dock.app.'))
            ..._buildDockAppAtomOptions(context, node, zh)
          else if (node.kind == KitModNodeKind.atom)
            ..._buildSchemaAtomOptions(context, node, zh),
          if (node.kind == KitModNodeKind.text ||
              node.kind == KitModNodeKind.button ||
              node.kind == KitModNodeKind.toggle ||
              node.kind == KitModNodeKind.ring ||
              node.kind == KitModNodeKind.popover)
            KitSettingsRow(
              label: zh ? '显示文字 / 模板' : 'Text / Template',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  SizedBox(
                    width: 210,
                    child: KitSettingsTextField(
                      controller: _textCtrl,
                      autofocus: false,
                      maxLength: 120,
                      hint: zh ? '支持 {{变量}} 占位符' : 'Supports {{path}}',
                      onSubmitted: () => _mutateSelectedNode(
                        (n) => n.copyWith(text: _textCtrl.text),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  KitSettingsButton(
                    label: zh ? '应用' : 'Set',
                    onTap: () => _mutateSelectedNode(
                      (n) => n.copyWith(text: _textCtrl.text),
                    ),
                  ),
                ],
              ),
            ),
          if (node.kind == KitModNodeKind.ring ||
              node.kind == KitModNodeKind.bar ||
              node.kind == KitModNodeKind.toggle ||
              node.kind == KitModNodeKind.slider)
            KitSettingsRow(
              label: zh ? '数值绑定表达式' : 'Value Expression',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  SizedBox(
                    width: 210,
                    child: KitSettingsTextField(
                      controller: _valueExprCtrl,
                      autofocus: false,
                      maxLength: 80,
                      hint: '{{system.cpu}} / state.count',
                      onSubmitted: () => _mutateSelectedNode(
                        (n) => n.copyWith(valueExpr: _valueExprCtrl.text.trim()),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  KitSettingsButton(
                    label: zh ? '应用' : 'Set',
                    onTap: () => _mutateSelectedNode(
                      (n) => n.copyWith(valueExpr: _valueExprCtrl.text.trim()),
                    ),
                  ),
                ],
              ),
            ),
          if (node.kind == KitModNodeKind.chart ||
              node.kind == KitModNodeKind.list)
            KitSettingsRow(
              label: zh ? '数组序列绑定' : 'Series / List Path',
              trailing: SizedBox(
                width: 230,
                child: KitSettingsTextField(
                  controller: _seriesExprCtrl,
                  autofocus: false,
                  maxLength: 80,
                  hint: 'system.cpuHistory',
                  onSubmitted: () => _mutateSelectedNode(
                    (n) => n.copyWith(seriesExpr: _seriesExprCtrl.text.trim()),
                  ),
                ),
              ),
            ),
          if (node.kind == KitModNodeKind.image)
            KitSettingsRow(
              label: zh ? '图片地址 / 变量' : 'Image URL / Binding',
              trailing: SizedBox(
                width: 230,
                child: KitSettingsTextField(
                  controller: _imageUrlCtrl,
                  autofocus: false,
                  maxLength: 200,
                  hint: '{{media.artUrl}}',
                  onSubmitted: () => _mutateSelectedNode(
                    (n) => n.copyWith(imageUrl: _imageUrlCtrl.text.trim()),
                  ),
                ),
              ),
            ),
          if (node.kind == KitModNodeKind.icon ||
              node.kind == KitModNodeKind.button ||
              node.kind == KitModNodeKind.popover)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    zh ? '组件图标（点选）' : 'Node Icon',
                    style: KitSettingsType.rowLabel(context),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      for (final ic in _commonIcons)
                        KitSettingsChip(
                          label: '',
                          icon: kitModIconForName(ic),
                          selected: node.icon == ic,
                          onTap: () => _mutateSelectedNode(
                            (n) => n.copyWith(icon: ic),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          KitSettingsRow(
            label: zh ? '显示条件 (visibleWhen)' : 'Visibility Condition',
            trailing: SizedBox(
              width: 230,
              child: KitSettingsTextField(
                controller: _visibleWhenCtrl,
                autofocus: false,
                maxLength: 100,
                hint: 'system.cpu >= 50',
                onSubmitted: () => _mutateSelectedNode(
                  (n) => n.copyWith(visibleWhen: _visibleWhenCtrl.text.trim()),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final (labelEn, labelZh, expr)
                    in <(String, String, String)>[
                      ('Always', '始终显示', ''),
                      if (_draft?.id.startsWith('panel.dock_app_menu') ??
                          false) ...const <(String, String, String)>[
                        ('App Running', '应用运行中', 'app.running == true'),
                        ('Multiple Windows', '多窗口', 'app.windowCount > 1'),
                      ],
                      ('On Battery', '电池供电', 'battery.charging == false'),
                      ('Low Battery ≤25%', '低电 ≤25%', 'battery.percent <= 25'),
                      ('Media Playing', '正在播放', 'media.playing == true'),
                      ('High CPU ≥60%', 'CPU ≥60%', 'system.cpu >= 60'),
                      ('Dark Mode', '深色模式', 'theme.dark == true'),
                      ('Wi-Fi Connected', '已连 Wi-Fi', 'wifi.connected == true'),
                    ])
                  KitSettingsChip(
                    label: zh ? labelZh : labelEn,
                    selected: node.visibleWhen.trim() == expr,
                    onTap: () => _mutateSelectedNode(
                      (n) => n.copyWith(visibleWhen: expr),
                      syncText: true,
                    ),
                  ),
              ],
            ),
          ),

          // Point-and-click variable binding picker!
          if (node.kind != KitModNodeKind.atom)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    zh
                        ? '一键插入实时数据变量（点选即绑定，无需手写代码）'
                        : 'Click-to-Bind Live Telemetry Variables',
                    style: KitSettingsType.rowLabel(context),
                  ),
                  const SizedBox(height: 6),
                  for (final group in kitModBuiltinBindings) ...<Widget>[
                    Padding(
                      padding: const EdgeInsets.only(top: 6, bottom: 4),
                      child: Text(
                        zh ? group.zhGroup : group.group,
                        style: KitSettingsType.note(context),
                      ),
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: <Widget>[
                        for (final item in group.items)
                          KitSettingsChip(
                            label: zh ? item.zhLabel : item.label,
                            selected:
                                node.valueExpr.contains(item.path) ||
                                node.text.contains(item.path) ||
                                node.seriesExpr.contains(item.path),
                            onTap: () {
                              final token = '{{${item.path}}}';
                              if (node.kind == KitModNodeKind.chart ||
                                  node.kind == KitModNodeKind.list) {
                                _mutateSelectedNode(
                                  (n) => n.copyWith(seriesExpr: item.path),
                                  syncText: true,
                                );
                              } else if (node.kind == KitModNodeKind.ring ||
                                  node.kind == KitModNodeKind.bar ||
                                  node.kind == KitModNodeKind.slider ||
                                  node.kind == KitModNodeKind.toggle) {
                                _mutateSelectedNode(
                                  (n) => n.copyWith(
                                    valueExpr: token,
                                    text: node.kind == KitModNodeKind.ring &&
                                            n.text.isEmpty
                                        ? token
                                        : n.text,
                                  ),
                                  syncText: true,
                                );
                              } else {
                                _mutateSelectedNode(
                                  (n) => n.copyWith(
                                    text: n.text.isEmpty ? token : '${n.text} $token',
                                  ),
                                  syncText: true,
                                );
                              }
                            },
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

          // Styling & spacing controls
          KitSettingsRow(
            label: zh ? '前景色角色' : 'Foreground Color',
            trailing: Wrap(
              spacing: 6,
              children: <Widget>[
                for (final r in <(String, String)>[
                  ('primary', zh ? '主色' : 'Ink'),
                  ('secondary', zh ? '次色' : 'Muted'),
                  ('accent', zh ? '强调色' : 'Accent'),
                  ('green', zh ? '绿' : 'Green'),
                  ('orange', zh ? '橙' : 'Orange'),
                  ('red', zh ? '红' : 'Red'),
                ])
                  KitSettingsChip(
                    label: r.$2,
                    selected: node.colorRole == r.$1,
                    onTap: () => _mutateSelectedNode(
                      (n) => n.copyWith(colorRole: r.$1),
                    ),
                  ),
              ],
            ),
          ),
          KitSettingsRow(
            label: zh ? '背景板样式' : 'Background',
            trailing: Wrap(
              spacing: 6,
              children: <Widget>[
                for (final r in <(String, String)>[
                  ('none', zh ? '透明' : 'None'),
                  ('surface', zh ? '面板' : 'Surface'),
                  ('pill', zh ? '胶囊' : 'Pill'),
                  ('accent', zh ? '强调淡色' : 'Tint'),
                ])
                  KitSettingsChip(
                    label: r.$2,
                    selected: node.bgRole == r.$1,
                    onTap: () => _mutateSelectedNode(
                      (n) => n.copyWith(bgRole: r.$1),
                    ),
                  ),
              ],
            ),
          ),
          if (node.kind == KitModNodeKind.card)
            KitSettingsRow(
              label: zh ? '卡片玻璃质感' : 'Card Glass Profile',
              trailing: Wrap(
                spacing: 6,
                children: <Widget>[
                  for (final p in <(String, String)>[
                    ('', zh ? '跟随预设' : 'Auto'),
                    ('flat', zh ? '扁平玻璃' : 'Flat'),
                    ('convex', zh ? '3D 凸面' : '3D Convex'),
                    ('solid', zh ? '实底' : 'Solid'),
                  ])
                    KitSettingsChip(
                      label: p.$2,
                      selected: node.glassProfile == p.$1,
                      onTap: () => _mutateSelectedNode(
                        (n) => n.copyWith(glassProfile: p.$1),
                      ),
                    ),
                ],
              ),
            ),
          if (node.kind == KitModNodeKind.text ||
              node.kind == KitModNodeKind.button ||
              node.kind == KitModNodeKind.toggle ||
              node.kind == KitModNodeKind.ring) ...<Widget>[
            KitSettingsSlider(
              label: zh ? '文字字号' : 'Font Size',
              value: (node.fontSize ?? 13).clamp(9, 36),
              min: 9,
              max: 36,
              step: 1,
              commitOnRelease: false,
              text: (v) => '${v.round()} px',
              onChanged: (v) =>
                  _mutateSelectedNode((n) => n.copyWith(fontSize: v.roundToDouble())),
            ),
            KitSettingsRow(
              label: zh ? '字重' : 'Font Weight',
              trailing: Wrap(
                spacing: 6,
                children: <Widget>[
                  for (final w in <(String, String)>[
                    ('normal', zh ? '常规' : 'Normal'),
                    ('medium', zh ? '中等' : 'Medium'),
                    ('semibold', zh ? '半粗' : 'Semibold'),
                    ('bold', zh ? '粗体' : 'Bold'),
                  ])
                    KitSettingsChip(
                      label: w.$2,
                      selected: node.fontWeight == w.$1,
                      onTap: () => _mutateSelectedNode(
                        (n) => n.copyWith(fontWeight: w.$1),
                      ),
                    ),
                ],
              ),
            ),
          ],
          KitSettingsSlider(
            label: zh ? '圆角半径' : 'Corner Radius',
            value: (node.radius ?? 10).clamp(0, 28),
            min: 0,
            max: 28,
            step: 2,
            commitOnRelease: false,
            text: (v) => '${v.round()} px',
            onChanged: (v) =>
                _mutateSelectedNode((n) => n.copyWith(radius: v.roundToDouble())),
          ),
          KitSettingsSlider(
            label: zh ? '内边距' : 'Padding',
            value: node.padding.clamp(0, 24),
            min: 0,
            max: 24,
            step: 2,
            commitOnRelease: false,
            text: (v) => '${v.round()} px',
            onChanged: (v) =>
                _mutateSelectedNode((n) => n.copyWith(padding: v.roundToDouble())),
          ),
          KitSettingsSlider(
            label: zh ? '子项间距' : 'Child Gap',
            value: node.gap.clamp(0, 24),
            min: 0,
            max: 24,
            step: 2,
            commitOnRelease: false,
            text: (v) => '${v.round()} px',
            onChanged: (v) =>
                _mutateSelectedNode((n) => n.copyWith(gap: v.roundToDouble())),
          ),
          KitSettingsRow(
            label: zh ? '对齐方式' : 'Align',
            trailing: Wrap(
              spacing: 6,
              children: <Widget>[
                for (final a in <(String, String)>[
                  ('start', zh ? '靠前' : 'Start'),
                  ('center', zh ? '居中' : 'Center'),
                  ('end', zh ? '靠后' : 'End'),
                  ('stretch', zh ? '拉伸' : 'Stretch'),
                ])
                  KitSettingsChip(
                    label: a.$2,
                    selected: node.align == a.$1,
                    onTap: () => _mutateSelectedNode(
                      (n) => n.copyWith(align: a.$1),
                    ),
                  ),
              ],
            ),
          ),

          // Interaction / Action configuration
          _buildActionPickerSection(
            context: context,
            zh: zh,
            title: zh ? '点击交互动作' : 'Tap Action',
            action: selectedAction,
            defaultArg: '',
            onChanged: (next) => _mutateSelectedNode(
              (n) => n.copyWith(
                clearOnTap: next == null,
                onTap: next,
              ),
              syncText: true,
            ),
          ),
          if (selectedAction != null &&
              (selectedAction.kind == KitModActionKind.shellCommand ||
                  selectedAction.kind == KitModActionKind.openUrl))
            KitSettingsRow(
              label: selectedAction.kind == KitModActionKind.openUrl
                  ? 'URL'
                  : (zh ? 'Shell 命令' : 'Command'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  SizedBox(
                    width: 210,
                    child: KitSettingsTextField(
                      controller: _actionTargetCtrl,
                      autofocus: false,
                      maxLength: 200,
                      hint: selectedAction.kind == KitModActionKind.openUrl
                          ? 'https://...'
                          : 'alacritty &',
                      onSubmitted: () => _mutateSelectedNode(
                        (n) => n.copyWith(
                          onTap: (n.onTap ?? const KitModAction()).copyWith(
                            target: _actionTargetCtrl.text.trim(),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  KitSettingsButton(
                    label: zh ? '应用' : 'Set',
                    onTap: () => _mutateSelectedNode(
                      (n) => n.copyWith(
                        onTap: (n.onTap ?? const KitModAction()).copyWith(
                          target: _actionTargetCtrl.text.trim(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          _buildActionPickerSection(
            context: context,
            zh: zh,
            title: zh ? '滚轮上滑动作' : 'Scroll Up',
            action: node.onScrollUp,
            defaultArg: '+5',
            onChanged: (next) => _mutateSelectedNode(
              (n) => n.copyWith(
                clearOnScrollUp: next == null,
                onScrollUp: next,
              ),
            ),
          ),
          _buildActionPickerSection(
            context: context,
            zh: zh,
            title: zh ? '滚轮下滑动作' : 'Scroll Down',
            action: node.onScrollDown,
            defaultArg: '-5',
            onChanged: (next) => _mutateSelectedNode(
              (n) => n.copyWith(
                clearOnScrollDown: next == null,
                onScrollDown: next,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 16),

      // External Data Sources (Shell / Waybar / HTTP JSON)
      KitSettingsSection(
        title: zh
            ? '外部数据源 (${d.dataSources.length})'
            : 'EXTERNAL DATA SOURCES (${d.dataSources.length})',
        children: <Widget>[
          for (var i = 0; i < d.dataSources.length; i++)
            _DataSourceRow(
              source: d.dataSources[i],
              onChanged: (updated) {
                final list = List<KitModDataSource>.of(d.dataSources);
                list[i] = updated;
                _mutateDraft(d.copyWith(dataSources: list));
              },
              onRemove: () {
                final list = List<KitModDataSource>.of(d.dataSources)
                  ..removeAt(i);
                _mutateDraft(d.copyWith(dataSources: list));
              },
            ),
          KitSettingsRow(
            label: zh ? '添加外部数据源' : 'Add Data Source',
            note: zh
                ? '运行 Shell/Waybar 脚本或定时请求 HTTP JSON 接口，并在文本中使用 {{source.text}}'
                : 'Poll a Shell/Waybar script or HTTP JSON API and bind via {{source.text}}',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                KitSettingsButton(
                  label: zh ? '+ Shell 命令' : '+ Shell',
                  onTap: () {
                    final list = List<KitModDataSource>.of(d.dataSources)
                      ..add(
                        KitModDataSource(
                          id: 'cmd_${d.dataSources.length + 1}',
                          kind: KitModDataSourceKind.shell,
                          command: 'uptime -p',
                          intervalSeconds: 30,
                        ),
                      );
                    _mutateDraft(d.copyWith(dataSources: list));
                  },
                ),
                const SizedBox(width: 8),
                KitSettingsButton(
                  label: '+ HTTP',
                  onTap: () {
                    final list = List<KitModDataSource>.of(d.dataSources)
                      ..add(
                        KitModDataSource(
                          id: 'http_${d.dataSources.length + 1}',
                          kind: KitModDataSourceKind.http,
                          url: 'https://wttr.in/?format=%t',
                          intervalSeconds: 300,
                        ),
                      );
                    _mutateDraft(d.copyWith(dataSources: list));
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    ];
  }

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
