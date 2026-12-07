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
              label: zh ? '控制中心默认尺寸' : 'Control Center Size',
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
                    for (final iconName in _KitModStudioInspectorTabs._commonIcons)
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
                      for (final ic in _KitModStudioInspectorTabs._commonIcons)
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

}
