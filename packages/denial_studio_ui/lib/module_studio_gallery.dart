part of 'module_studio.dart';

extension _KitModStudioGallery on _KitModStudioPageState {
  KitModNode _defaultNodeFor(KitModNodeKind kind) {
    final id = _freshNodeId(kind);
    return switch (kind) {
      KitModNodeKind.row => KitModNode(id: id, kind: kind, gap: 6, align: 'center'),
      KitModNodeKind.column => KitModNode(id: id, kind: kind, gap: 6),
      KitModNodeKind.card => KitModNode(
        id: id,
        kind: kind,
        bgRole: 'surface',
        padding: 10,
        radius: 14,
        gap: 6,
      ),
      KitModNodeKind.stack => KitModNode(id: id, kind: kind, align: 'center'),
      KitModNodeKind.grid => KitModNode(id: id, kind: kind, columns: 2, gap: 6),
      KitModNodeKind.scroll => KitModNode(id: id, kind: kind, gap: 6),
      KitModNodeKind.canvas => KitModNode(
        id: id,
        kind: kind,
        width: 160,
        height: 96,
      ),
      KitModNodeKind.tileGrid => KitModNode(
        id: id,
        kind: kind,
        columns: 4,
        gap: 10,
      ),
      KitModNodeKind.spacer => KitModNode(id: id, kind: kind, width: 8, height: 8),
      KitModNodeKind.divider => KitModNode(id: id, kind: kind, height: 1),
      KitModNodeKind.text => KitModNode(
        id: id,
        kind: kind,
        text: '{{time.hhmm}}',
        fontSize: 13,
      ),
      KitModNodeKind.icon => KitModNode(
        id: id,
        kind: kind,
        icon: 'sparkles',
        colorRole: 'accent',
      ),
      KitModNodeKind.image => KitModNode(
        id: id,
        kind: kind,
        width: 36,
        height: 36,
        radius: 8,
      ),
      KitModNodeKind.ring => KitModNode(
        id: id,
        kind: kind,
        valueExpr: '{{system.cpu}}',
        text: '{{system.cpu}}%',
        width: 48,
        height: 48,
        colorRole: 'accent',
      ),
      KitModNodeKind.bar => KitModNode(
        id: id,
        kind: kind,
        valueExpr: '{{system.ram}}',
        colorRole: 'accent',
      ),
      KitModNodeKind.chart => KitModNode(
        id: id,
        kind: kind,
        seriesExpr: 'system.cpuHistory',
        height: 32,
        colorRole: 'accent',
      ),
      KitModNodeKind.list => KitModNode(
        id: id,
        kind: kind,
        seriesExpr: 'system.cpuHistory',
        itemTemplate: KitModNode(
          id: '${id}_item',
          kind: KitModNodeKind.text,
          text: '• {{item}}',
        ),
      ),
      KitModNodeKind.button => KitModNode(
        id: id,
        kind: kind,
        text: 'Action',
        icon: 'bolt.fill',
        onTap: const KitModAction(
          kind: KitModActionKind.incrementState,
          key: 'count',
          delta: 1,
        ),
      ),
      KitModNodeKind.toggle => KitModNode(
        id: id,
        kind: kind,
        text: 'Switch',
        valueExpr: 'state.active',
        onChanged: const KitModAction(
          kind: KitModActionKind.toggleState,
          key: 'active',
        ),
      ),
      KitModNodeKind.slider => KitModNode(
        id: id,
        kind: kind,
        valueExpr: 'state.count',
        maxValue: 100,
        onChanged: const KitModAction(
          kind: KitModActionKind.setStateValue,
          key: 'count',
        ),
      ),
      KitModNodeKind.popover => KitModNode(
        id: id,
        kind: kind,
        text: 'Details',
        icon: 'info.circle',
        onTap: const KitModAction(kind: KitModActionKind.openPopover),
        popoverContent: KitModNode(
          id: '${id}_pop',
          kind: KitModNodeKind.column,
          children: <KitModNode>[
            KitModNode(
              id: '${id}_pop_txt',
              kind: KitModNodeKind.text,
              text: 'CPU {{system.cpu}}% / RAM {{system.ram}}%',
            ),
          ],
        ),
      ),
      KitModNodeKind.expandable => KitModNode(
        id: id,
        kind: kind,
        text: 'More Options',
        icon: 'chevron.right',
        children: <KitModNode>[
          KitModNode(
            id: '${id}_body',
            kind: KitModNodeKind.text,
            text: 'Collapsible details',
          ),
        ],
      ),
      KitModNodeKind.tabs => KitModNode(
        id: id,
        kind: kind,
        children: <KitModNode>[
          KitModNode(
            id: '${id}_tab1',
            kind: KitModNodeKind.column,
            text: 'Tab 1',
            children: <KitModNode>[
              KitModNode(
                id: '${id}_t1_txt',
                kind: KitModNodeKind.text,
                text: 'First tab content',
              ),
            ],
          ),
          KitModNode(
            id: '${id}_tab2',
            kind: KitModNodeKind.column,
            text: 'Tab 2',
            children: <KitModNode>[
              KitModNode(
                id: '${id}_t2_txt',
                kind: KitModNodeKind.text,
                text: 'Second tab content',
              ),
            ],
          ),
        ],
      ),
      KitModNodeKind.input => KitModNode(
        id: id,
        kind: kind,
        text: 'Filter...',
        icon: 'magnifyingglass',
        valueExpr: 'query',
      ),
      KitModNodeKind.dropZone => KitModNode(
        id: id,
        kind: kind,
        padding: 12,
        children: <KitModNode>[
          KitModNode(
            id: '${id}_hint',
            kind: KitModNodeKind.text,
            text: 'Drop files here',
          ),
        ],
      ),
      KitModNodeKind.markdown => KitModNode(
        id: id,
        kind: kind,
        text: '# Heading\n\nBody text',
      ),
      KitModNodeKind.select => KitModNode(
        id: id,
        kind: kind,
        options: const <Map<String, Object?>>[
          <String, Object?>{'value': 'a', 'label': 'Option A'},
        ],
        selectedValue: 'a',
      ),
      KitModNodeKind.atom => KitModNode(
        id: id,
        kind: kind,
        atomId: kitModAtoms.all.isNotEmpty
            ? kitModAtoms.all.first.id
            : 'audio.slider',
        icon: kitModAtoms.all.isNotEmpty
            ? kitModAtoms.all.first.icon
            : 'speaker.wave.3.fill',
      ),
    };
  }


  Widget _buildGallery(BuildContext context) {
    final zh = kitIsChinese(context);
    final saved = kitModules.all;
    final blueprints = _galleryFilter == null
        ? KitModBlueprints.all
        : <KitModSpec>[
            for (final bp in KitModBlueprints.all)
              if (bp.hosts.contains(_galleryFilter)) bp,
          ];

    return KitSettingsScrollView(
      children: <Widget>[
        KitSettingsSection(
          title: zh ? '开始创作' : 'CREATE',
          note: zh
              ? '创建一次即可投放到顶栏、程序坞、控制中心或通知中心桌面小组件。'
              : 'Author once and deploy to Top Bar, Dock, Control Center, or Widgets.',
          children: <Widget>[
            KitSettingsRow(
              label: zh ? '新建自定义模块' : 'New Module',
              note: zh
                  ? '从空白画布开始自由拼装任意组件、数据与动作'
                  : 'Start with a clean declarative tree and live bindings',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  KitSettingsButton(
                    label: zh ? '导入 JSON' : 'Import JSON',
                    icon: Icons.download_rounded,
                    onTap: () => _rebuild(() => _showImport = !_showImport),
                  ),
                  const SizedBox(width: 8),
                  KitSettingsButton(
                    label: zh ? '新建空白模块' : 'New Blank',
                    icon: Icons.add_rounded,
                    primary: true,
                    onTap: _createBlank,
                  ),
                ],
              ),
            ),
            if (_showImport)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _MultilineJsonBox(
                      controller: _importCtrl,
                      hint: zh
                          ? '在此粘贴导出的模块 JSON 配置…'
                          : 'Paste exported module JSON here…',
                    ),
                    if (_importError != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          _importError!,
                          style: KitSettingsType.caption(
                            context,
                            color: const Color(0xffff453a),
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: <Widget>[
                        KitSettingsButton(
                          label: zh ? '从剪贴板读取' : 'Paste',
                          icon: Icons.content_paste_rounded,
                          onTap: () async {
                            final clip = await Clipboard.getData('text/plain');
                            if (clip?.text != null && mounted) {
                              _rebuild(() {
                                _importCtrl.text = clip!.text!;
                                _importError = null;
                              });
                            }
                          },
                        ),
                        const SizedBox(width: 8),
                        KitSettingsButton(
                          label: zh ? '解析并打开编辑器' : 'Import & Edit',
                          primary: true,
                          onTap: () {
                            final parsed = KitModSpec.importJsonString(
                              _importCtrl.text,
                            );
                            if (parsed.spec == null) {
                              _rebuild(() => _importError = parsed.error);
                              return;
                            }
                            final imported = parsed.spec!.copyWith(
                              id: kitModules.byId(parsed.spec!.id) != null
                                  ? kitModules.freshId(parsed.spec!.name)
                                  : parsed.spec!.id,
                            );
                            _showImport = false;
                            _importCtrl.clear();
                            _importError = null;
                            _openEditor(imported);
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        StudioPackBrowserSection(
          onOpenPack: (pack) => _openPackSession(pack, openCodeTab: true),
          onOpenModule: _openEditor,
        ),
        const SizedBox(height: 16),
        KitSettingsSection(
          title: zh ? '我的自定义模块 (${saved.length})' : 'MY MODULES (${saved.length})',
          children: <Widget>[
            if (saved.isEmpty)
              KitSettingsRow(
                label: zh ? '还没有自定义模块' : 'No custom modules yet',
                note: zh
                    ? '点击上方「新建空白模块」或从下方蓝图模板库一键克隆。'
                    : 'Click New Blank above or clone any blueprint below.',
                trailing: const SizedBox.shrink(),
              )
            else
              for (final spec in saved)
                _SavedModuleRow(
                  spec: spec,
                  onEdit: () => _openEditor(spec),
                  onDuplicate: () {
                    final dup = spec.copyWith(
                      id: kitModules.freshId(spec.name),
                      name: '${spec.name} (Copy)',
                    );
                    kitModules.upsert(dup);
                    syncKitDeclarativeModules();
                  },
                  onCopyJson: () async {
                    await Clipboard.setData(
                      ClipboardData(text: spec.exportJsonString()),
                    );
                    if (mounted) {
                      _rebuild(() {
                        _statusMessage = zh
                            ? '已复制「${spec.name}」的 JSON 到剪贴板'
                            : 'Copied JSON for "${spec.name}"';
                      });
                    }
                  },
                  onDelete: () {
                    kitModules.remove(spec.id);
                    syncKitDeclarativeModules();
                  },
                ),
          ],
        ),
        if (_statusMessage != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              _statusMessage!,
              style: KitSettingsType.caption(
                context,
                color: KitStyle.of(context).accent(context.shellTheme),
              ),
            ),
          ),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Row(
            children: <Widget>[
              Text(
                zh ? '蓝图模板库 (${blueprints.length})' : 'BLUEPRINTS (${blueprints.length})',
                style: KitSettingsType.sectionTitle(context),
              ),
              const Spacer(),
            ],
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            KitSettingsChip(
              label: zh ? '全部' : 'All',
              selected: _galleryFilter == null,
              onTap: () => _rebuild(() => _galleryFilter = null),
            ),
            for (final h in KitModHost.values)
              KitSettingsChip(
                label: zh ? h.zhLabel : h.label,
                selected: _galleryFilter == h,
                onTap: () => _rebuild(() => _galleryFilter = h),
              ),
          ],
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final twoCol = constraints.maxWidth >= 520;
            final cardW = twoCol
                ? (constraints.maxWidth - 12) / 2
                : constraints.maxWidth;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: <Widget>[
                for (final bp in blueprints)
                  SizedBox(
                    width: cardW,
                    child: _BlueprintCard(
                      spec: bp,
                      onClone: () => _cloneFromBlueprint(bp),
                    ),
                  ),
              ],
            );
          },
        ),
        if (kitModAtoms.all.isNotEmpty) ...<Widget>[
          const SizedBox(height: 18),
          KitSettingsSection(
            title: zh
                ? '克隆内置系统组件 (${kitModAtoms.all.length})'
                : 'CLONE NATIVE COMPONENTS (${kitModAtoms.all.length})',
            note: zh
                ? '一键把任意内置滑块、开关、播放器或日历包装成可自由拼装与改样的自定义模块。'
                : 'Clone any native slider, toggle, player, or calendar into an editable multi-surface module.',
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (final atom in kitModAtoms.all)
                      KitSettingsButton(
                        label: zh ? atom.zhLabel : atom.label,
                        icon: kitModIconForName(atom.icon),
                        onTap: () => _cloneFromAtom(atom),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
        if (widget.showBuiltInPanelCloner) ...<Widget>[
        const SizedBox(height: 18),
        KitSettingsSection(
          title: zh
              ? '克隆并改造预设面板与弹层'
              : 'CUSTOMIZE PRESET PANELS & POPOVERS',
          note: zh
              ? '先选目标预设（默认当前预设），即可一键克隆其控制中心、通知中心、程序坞应用右键菜单或 6 个系统弹层并可视化编辑。'
              : 'Pick a preset (defaults to active) to clone and edit its Control Center, Notification Center, Dock App Menu, or any of the 6 detail popovers.',
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  for (final arch in KitShellArchetype.values)
                    KitSettingsChip(
                      label: arch.label,
                      selected: _cloneArchetype == arch,
                      onTap: () => _rebuild(() => _cloneArchetype = arch),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  KitSettingsButton(
                    label: () {
                      registerCoreShellManifests();
                      final custom = shellManifestRegistry
                          .hasUserSurfaceOverride(
                            _cloneArchetype.name,
                            'primaryPanel',
                          );
                      return zh
                          ? '${_cloneArchetype.label} 控制中心${custom ? '（已自定）' : ''}'
                          : '${_cloneArchetype.label} Control Center${custom ? ' (Custom)' : ''}';
                    }(),
                    icon: kitModIconForName('slider.horizontal.3'),
                    primary: shellManifestRegistry.hasUserSurfaceOverride(
                      _cloneArchetype.name,
                      'primaryPanel',
                    ),
                    onTap: () {
                      registerCoreShellManifests();
                      final cloned = shellManifestRegistry.cloneSurfaceToUser(
                        _cloneArchetype.name,
                        'primaryPanel',
                      );
                      if (cloned != null) _openEditor(cloned);
                    },
                  ),
                  KitSettingsButton(
                    label: () {
                      registerCoreShellManifests();
                      final custom = shellManifestRegistry
                          .hasUserSurfaceOverride(
                            _cloneArchetype.name,
                            'notificationPanel',
                          );
                      return zh
                          ? '${_cloneArchetype.label} 通知中心${custom ? '（已自定）' : ''}'
                          : '${_cloneArchetype.label} Notification Centre${custom ? ' (Custom)' : ''}';
                    }(),
                    icon: kitModIconForName('bell.fill'),
                    primary: shellManifestRegistry.hasUserSurfaceOverride(
                      _cloneArchetype.name,
                      'notificationPanel',
                    ),
                    onTap: () {
                      registerCoreShellManifests();
                      final cloned = shellManifestRegistry.cloneSurfaceToUser(
                        _cloneArchetype.name,
                        'notificationPanel',
                      );
                      if (cloned != null) _openEditor(cloned);
                    },
                  ),
                  KitSettingsButton(
                    label: zh
                        ? '${_cloneArchetype.label} 程序坞应用菜单${PresetDockMenuPacks.hasUserOverride(_cloneArchetype) ? '（已自定）' : ''}'
                        : '${_cloneArchetype.label} Dock App Menu${PresetDockMenuPacks.hasUserOverride(_cloneArchetype) ? ' (Custom)' : ''}',
                    icon: kitModIconForName('square.stack.3d.up'),
                    primary: PresetDockMenuPacks.hasUserOverride(
                      _cloneArchetype,
                    ),
                    onTap: () {
                      final cloned = PresetDockMenuPacks.cloneToUser(
                        _cloneArchetype,
                      );
                      _openEditor(cloned);
                    },
                  ),
                  KitSettingsButton(
                    label: zh
                        ? '${_cloneArchetype.label} 程序坞分隔线菜单${PresetDockSystemMenuPacks.hasUserOverride(_cloneArchetype) ? '（已自定）' : ''}'
                        : '${_cloneArchetype.label} Dock Menu${PresetDockSystemMenuPacks.hasUserOverride(_cloneArchetype) ? ' (Custom)' : ''}',
                    icon: kitModIconForName('dock.rectangle'),
                    primary: PresetDockSystemMenuPacks.hasUserOverride(
                      _cloneArchetype,
                    ),
                    onTap: () {
                      final cloned = PresetDockSystemMenuPacks.cloneToUser(
                        _cloneArchetype,
                      );
                      _openEditor(cloned);
                    },
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final kind in KitPopoverKind.values)
                    KitSettingsButton(
                      label: zh
                          ? '${kind.zhLabel}弹层${PresetPopoverPacks.hasUserOverride(kind, _cloneArchetype) ? '（已自定）' : ''}'
                          : '${kind.label}${PresetPopoverPacks.hasUserOverride(kind, _cloneArchetype) ? ' (Custom)' : ''}',
                      icon: kitModIconForName(kind.icon),
                      primary: PresetPopoverPacks.hasUserOverride(
                        kind,
                        _cloneArchetype,
                      ),
                      onTap: () {
                        final cloned = PresetPopoverPacks.cloneToUser(
                          kind,
                          _cloneArchetype,
                        );
                        _openEditor(cloned);
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
        ],
      ],
    );
  }

}
