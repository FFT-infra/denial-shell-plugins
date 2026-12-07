part of 'dock_settings_panel.dart';

extension _DockContentPage on _DockSettingsPanelState {
  void _movePickedPart(DockZones zones, int by) {
    final picked = _pickedPart;
    if (picked == null) return;
    final lists = <List<String>>[
      List<String>.of(zones.leading),
      List<String>.of(zones.trailing),
    ];
    final (zone, at) = picked;
    if (zone < 0 || zone > 1 || at < 0 || at >= lists[zone].length) return;
    final to = at + by;
    if (to >= 0 && to < lists[zone].length) {
      final item = lists[zone].removeAt(at);
      lists[zone].insert(to, item);
      _rebuild(() => _pickedPart = (zone, to));
    } else {
      final targetZone = zone + by;
      if (targetZone < 0 || targetZone > 1) return;
      final item = lists[zone].removeAt(at);
      final place = by > 0 ? 0 : lists[targetZone].length;
      lists[targetZone].insert(place, item);
      _rebuild(() => _pickedPart = (targetZone, place));
    }
    _controller.setZones(DockZones(leading: lists[0], trailing: lists[1]));
  }

  void _removePickedPart(DockZones zones) {
    final picked = _pickedPart;
    if (picked == null) return;
    final lists = <List<String>>[
      List<String>.of(zones.leading),
      List<String>.of(zones.trailing),
    ];
    if (picked.$1 < 0 ||
        picked.$1 > 1 ||
        picked.$2 < 0 ||
        picked.$2 >= lists[picked.$1].length) {
      return;
    }
    lists[picked.$1].removeAt(picked.$2);
    _rebuild(() => _pickedPart = null);
    _controller.setZones(DockZones(leading: lists[0], trailing: lists[1]));
  }

  void _dropDockPart(
    DockZones zones, {
    required int fromZone,
    required int fromIndex,
    required int toZone,
    required int toIndex,
  }) {
    final lists = <List<String>>[
      List<String>.of(zones.leading),
      List<String>.of(zones.trailing),
    ];
    if (fromZone < 0 ||
        fromZone > 1 ||
        fromIndex < 0 ||
        fromIndex >= lists[fromZone].length ||
        toZone < 0 ||
        toZone > 1) {
      return;
    }
    final item = lists[fromZone].removeAt(fromIndex);
    var insertAt = toIndex;
    if (fromZone == toZone && fromIndex < insertAt) {
      insertAt -= 1;
    }
    insertAt = insertAt.clamp(0, lists[toZone].length);
    lists[toZone].insert(insertAt, item);
    _rebuild(() => _pickedPart = (toZone, insertAt));
    _controller.setZones(DockZones(leading: lists[0], trailing: lists[1]));
  }

  void _addDockPart(DockZones zones, String id) {
    final lists = <List<String>>[
      List<String>.of(zones.leading),
      List<String>.of(zones.trailing),
    ];
    final single = !DockPart.repeats(id) && (kitParts[id]?.single ?? true);
    if (single) {
      for (final list in lists) {
        list.remove(id);
      }
    }
    final target = _addZoneTarget.clamp(0, 1);
    lists[target].add(id);
    _rebuild(() => _pickedPart = (target, lists[target].length - 1));
    _controller.setZones(DockZones(leading: lists[0], trailing: lists[1]));
  }

  List<Widget> _contentPage(BuildContext context, DockSettings settings) {
    final look = dockLookNow(settings);
    final floating = look.shape == DockShape.floating;
    final theme = context.shellTheme;
    final zones = settings.zones;
    final zoneLists = <List<String>>[zones.leading, zones.trailing];
    var picked = _pickedPart;
    if (picked != null &&
        (picked.$1 < 0 ||
            picked.$1 > 1 ||
            picked.$2 < 0 ||
            picked.$2 >= zoneLists[picked.$1].length)) {
      picked = null;
    }
    final pickedId =
        picked == null ? null : zoneLists[picked.$1][picked.$2];
    final availableParts = <String>[
      for (final id in <String>[
        ...DockPart.all,
        ...kitParts.idsFor(KitHostKind.dock),
      ])
        if (DockPart.repeats(id) ||
            ((kitParts[id]?.single ?? true) && !zones.contains(id)))
          id,
    ];
    // Deduplicate while preserving order.
    final seenPalette = <String>{};
    final palette = <String>[
      for (final id in availableParts)
        if (seenPalette.add(id)) id,
    ];
    final presetFolders = DockExtras.presetFolders();

    return <Widget>[
      KitSettingsSection(
        title: _t('Dock Parts & Zones (Drag to Reorder)', '部件与分区布局（支持拖拽排序）'),
        note: _t(
          'Drag any part chip directly within or across Before / After zones to reorder, or use the quick side switches below. A locked Dock ignores drags on the bar itself.',
          '可直接按住并拖动任意部件胶囊在「前置 / 后置」区域内或跨区排序，也可使用下方快捷位置开关；锁定后将禁止直接拖拽程序坞。',
        ),
        children: <Widget>[
          KitSettingsSegmentedRow<DockSide>(
            label: _t('Launcher', '启动台'),
            value: settings.launcherSide,
            options: <KitSegmentOption<DockSide>>[
              KitSegmentOption<DockSide>(
                value: DockSide.left,
                label: _t('Left', '左侧'),
              ),
              KitSegmentOption<DockSide>(
                value: DockSide.right,
                label: _t('Right', '右侧'),
              ),
              KitSegmentOption<DockSide>(
                value: DockSide.hidden,
                label: _t('Hidden', '隐藏'),
              ),
            ],
            onChanged: (v) => _controller.setLauncherSide(v),
          ),
          KitSettingsSegmentedRow<DockSide>(
            label: _t('Folders & Trash', '文件夹与废纸篓'),
            value: settings.extrasSide,
            options: <KitSegmentOption<DockSide>>[
              KitSegmentOption<DockSide>(
                value: DockSide.left,
                label: _t('Left', '左侧'),
              ),
              KitSegmentOption<DockSide>(
                value: DockSide.right,
                label: _t('Right', '右侧'),
              ),
              KitSegmentOption<DockSide>(
                value: DockSide.hidden,
                label: _t('Hidden', '隐藏'),
              ),
            ],
            onChanged: (v) => _controller.setExtrasSide(v),
          ),
          KitSettingsToggle(
            label: _t('Show Trash', '显示废纸篓'),
            value: settings.showTrash,
            onChanged: (v) => _controller.setShowTrash(show: v),
          ),
          for (var z = 0; z < 2; z++)
            DragTarget<({int zone, int index, String id})>(
              onWillAcceptWithDetails: (_) => true,
              onAcceptWithDetails: (details) => _dropDockPart(
                zones,
                fromZone: details.data.zone,
                fromIndex: details.data.index,
                toZone: z,
                toIndex: zoneLists[z].length,
              ),
              builder: (context, candidateData, _) {
                final hoveringZone = candidateData.isNotEmpty;
                final accent = KitStyle.of(context).accent(theme);
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                  color: hoveringZone
                      ? accent.withValues(alpha: 0.08)
                      : const Color(0x00000000),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      SizedBox(
                        width: 68,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            z == 0 ? _t('Before', '前置区域') : _t('After', '后置区域'),
                            style: KitSettingsType.caption(context),
                          ),
                        ),
                      ),
                      Expanded(
                        child: zoneLists[z].isEmpty
                            ? Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  hoveringZone
                                      ? _t('Drop here', '松手放置到此区')
                                      : _t('Empty (drag parts here)', '空（可拖入部件）'),
                                  style: KitSettingsType.note(
                                    context,
                                    color: hoveringZone ? accent : null,
                                  ),
                                ),
                              )
                            : Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: <Widget>[
                                  for (var at = 0; at < zoneLists[z].length; at++)
                                    () {
                                      final partId = zoneLists[z][at];
                                      final (label, icon) = _dockPartLabel(partId);
                                      final payload = (
                                        zone: z,
                                        index: at,
                                        id: partId,
                                      );
                                      final chip = KitSettingsChip(
                                        label: label,
                                        icon: icon,
                                        selected: picked == (z, at),
                                        onTap: () => _rebuild(
                                          () => _pickedPart = picked == (z, at)
                                              ? null
                                              : (z, at),
                                        ),
                                      );
                                      return DragTarget<
                                        ({int zone, int index, String id})
                                      >(
                                        onWillAcceptWithDetails: (d) =>
                                            d.data.zone != z || d.data.index != at,
                                        onAcceptWithDetails: (d) => _dropDockPart(
                                          zones,
                                          fromZone: d.data.zone,
                                          fromIndex: d.data.index,
                                          toZone: z,
                                          toIndex: at,
                                        ),
                                        builder: (context, chipCandidates, _) {
                                          final highlight =
                                              chipCandidates.isNotEmpty;
                                          return Draggable<
                                            ({int zone, int index, String id})
                                          >(
                                            data: payload,
                                            feedback: Opacity(
                                              opacity: 0.92,
                                              child: KitSettingsChip(
                                                label: label,
                                                icon: icon,
                                                selected: true,
                                                onTap: null,
                                              ),
                                            ),
                                            childWhenDragging: Opacity(
                                              opacity: 0.32,
                                              child: chip,
                                            ),
                                            child: Container(
                                              padding: highlight
                                                  ? const EdgeInsets.only(left: 3)
                                                  : EdgeInsets.zero,
                                              decoration: highlight
                                                  ? BoxDecoration(
                                                      border: Border(
                                                        left: BorderSide(
                                                          color: accent,
                                                          width: 2.5,
                                                        ),
                                                      ),
                                                    )
                                                  : null,
                                              child: chip,
                                            ),
                                          );
                                        },
                                      );
                                    }(),
                                ],
                              ),
                      ),
                    ],
                  ),
                );
              },
            ),
          KitSettingsRow(
            label: pickedId == null
                ? _t('Select a part above to reorder', '点选上方部件以调整顺序')
                : _dockPartLabel(pickedId).$1,
            enabled: pickedId != null,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                KitSettingsButton(
                  label: _t('Left', '左移'),
                  icon: Icons.chevron_left_rounded,
                  onTap: picked == null ? null : () => _movePickedPart(zones, -1),
                ),
                const SizedBox(width: 6),
                KitSettingsButton(
                  label: _t('Right', '右移'),
                  icon: Icons.chevron_right_rounded,
                  onTap: picked == null ? null : () => _movePickedPart(zones, 1),
                ),
                const SizedBox(width: 6),
                KitSettingsButton(
                  label: _t('Remove', '移除'),
                  danger: true,
                  onTap: picked == null ? null : () => _removePickedPart(zones),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        _t('Add part, divider or spacer to', '添加部件、分隔线或留白到'),
                        style: KitSettingsType.rowLabel(context),
                      ),
                    ),
                    KitSegmentedControl<int>(
                      value: _addZoneTarget,
                      options: <KitSegmentOption<int>>[
                        KitSegmentOption<int>(
                          value: 0,
                          label: _t('Before', '前置'),
                        ),
                        KitSegmentOption<int>(
                          value: 1,
                          label: _t('After', '后置'),
                        ),
                      ],
                      onChanged: (z) => _rebuild(() => _addZoneTarget = z),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final id in palette)
                      () {
                        final (label, _) = _dockPartLabel(id);
                        return KitSettingsChip(
                          label: label,
                          icon: Icons.add_rounded,
                          selected: false,
                          onTap: () => _addDockPart(zones, id),
                        );
                      }(),
                  ],
                ),
              ],
            ),
          ),
          if (settings.explicitZones != null)
            KitSettingsRow(
              label: _t(
                'Follow quick side switches',
                '恢复跟随上方快捷位置开关',
              ),
              trailing: KitSettingsButton(
                label: _t('Reset', '还原'),
                onTap: () {
                  _rebuild(() => _pickedPart = null);
                  _controller.clearExplicitZones();
                },
              ),
            ),
          if (!floating)
            KitSettingsSegmentedRow<DockAlign>(
              label: _t('Edge bar alignment', '贴边通栏对齐方式'),
              expanded: true,
              value: settings.align,
              options: <KitSegmentOption<DockAlign>>[
                KitSegmentOption<DockAlign>(
                  value: DockAlign.packed,
                  label: _t('One group', '整体居中'),
                  icon: Icons.align_horizontal_center,
                ),
                KitSegmentOption<DockAlign>(
                  value: DockAlign.center,
                  label: _t('Centered', '两端分开，居中'),
                  icon: Icons.format_align_center,
                ),
                KitSegmentOption<DockAlign>(
                  value: DockAlign.start,
                  label: _t('At the start', '两端分开，靠起始'),
                  icon: Icons.format_align_left,
                ),
              ],
              onChanged: (v) => _controller.applyLayout({'align': v.key}),
            ),
          KitSettingsToggle(
            label: _t('Lock the Dock', '锁定程序坞内容'),
            value: settings.lockItems,
            onChanged: (v) => _controller.setLockItems(locked: v),
          ),
        ],
      ),
      KitSettingsSection(
        title: _t('Running Apps, Suggestions & Recents', '运行应用、建议与最近使用'),
        children: <Widget>[
          KitSettingsToggle(
            label: _t('Show unpinned running apps', '显示未固定的运行中应用'),
            note: _t(
              'When off, only pinned applications appear on the Dock.',
              '关闭后程序坞仅显示已固定的应用图标。',
            ),
            value: settings.showUnpinnedRunning,
            onChanged: (v) => _controller.setShowUnpinnedRunning(show: v),
          ),
          KitSettingsToggle(
            label: _t(
              'Show suggested and recent apps',
              '显示建议与最近使用的应用',
            ),
            value: settings.showSuggestions,
            onChanged: (v) => _controller.setShowSuggestions(show: v),
          ),
          KitSettingsSlider(
            label: _t('Recent app count', '最近应用数量'),
            note: settings.showSuggestions
                ? null
                : _t(
                    'Enable suggested and recent apps above first.',
                    '开启「显示建议与最近使用的应用」后生效。',
                  ),
            value: settings.recentCount.toDouble(),
            min: DockSettings.minRecentCount.toDouble(),
            max: DockSettings.maxRecentCount.toDouble(),
            step: 1,
            text: (v) => '${v.round()}',
            enabled: settings.showSuggestions,
            onChanged: (v) => _controller.setRecentCount(v.round()),
          ),
        ],
      ),
      KitSettingsSection(
        title: _t('Folders & Files', '文件夹与文件堆栈'),
        note: _t(
          'Clicking a folder fans out its contents; customize each folder view, sort order and stack icon below.',
          '点按文件夹图标展开堆栈内容；可在下方为每个文件夹单独设置展开方式、排序和叠放样式。',
        ),
        children: <Widget>[
          KitSettingsToggle(
            label: _t('Show hidden files in stacks', '在文件夹叠放中显示隐藏文件'),
            note: _t(
              'Include dotfiles when opening pinned folder fans, grids, lists, and submenus.',
              '在文件夹扇形、网格、列表及子菜单中显示以圆点开头的隐藏文件。',
            ),
            value: settings.folderShowHiddenFiles,
            onChanged: (v) => _controller.setFolderShowHiddenFiles(show: v),
          ),
          KitSettingsSlider(
            label: _t('Max fan items', '扇形展开最大项数'),
            note: _t(
              'Auto folder stacks switch to Grid when more items exist than this limit.',
              '设为自动视图时，超过该数量的文件夹将自动切换为网格展开。',
            ),
            value: settings.folderMaxFanItems.toDouble(),
            min: DockSettings.minFolderMaxFanItems.toDouble(),
            max: DockSettings.maxFolderMaxFanItems.toDouble(),
            step: 1,
            text: (v) => '${v.round()}',
            onReset:
                settings.folderMaxFanItems !=
                    DockSettings.defaultFolderMaxFanItems
                ? () => _controller.setFolderMaxFanItems(
                    DockSettings.defaultFolderMaxFanItems,
                  )
                : null,
            onChanged: (v) => _controller.setFolderMaxFanItems(v.round()),
          ),
          KitSettingsSlider(
            label: _t('Grid columns', '网格列数'),
            value: settings.folderGridColumns.toDouble(),
            min: DockSettings.minFolderGridColumns.toDouble(),
            max: DockSettings.maxFolderGridColumns.toDouble(),
            step: 1,
            text: (v) => '${v.round()}',
            onReset:
                settings.folderGridColumns !=
                    DockSettings.defaultFolderGridColumns
                ? () => _controller.setFolderGridColumns(
                    DockSettings.defaultFolderGridColumns,
                  )
                : null,
            onChanged: (v) => _controller.setFolderGridColumns(v.round()),
          ),
          if (presetFolders.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    _t('Quick-add preset folders', '快速添加常用文件夹'),
                    style: KitSettingsType.caption(context),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      for (final preset in presetFolders)
                        () {
                          final pinned = settings.folders.any(
                            (f) =>
                                normalizeFolderPath(f.path) ==
                                normalizeFolderPath(preset.path),
                          );
                          final label = _t(preset.en, preset.zh);
                          return KitSettingsChip(
                            label: label,
                            icon: pinned
                                ? Icons.check_rounded
                                : Icons.create_new_folder_outlined,
                            selected: pinned,
                            onTap: () {
                              if (pinned) {
                                _controller.removeFolder(preset.path);
                              } else {
                                _controller.addFolder(
                                  DockFolder(path: preset.path, label: label),
                                );
                              }
                            },
                          );
                        }(),
                    ],
                  ),
                ],
              ),
            ),
          if (settings.folders.isEmpty && settings.files.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              child: Text(
                _t('Nothing added yet.', '还没有添加文件夹或文件。'),
                style: KitSettingsType.caption(context),
              ),
            ),
          for (final folder in settings.folders) ...<Widget>[
            KitSettingsRow(
              leading: Icon(
                Icons.folder_rounded,
                size: 18,
                color: KitStyle.of(context).accent(theme),
              ),
              label: folder.label,
              note: folder.path,
              trailing: KitSettingsButton(
                label: _t('Remove', '移除'),
                danger: true,
                onTap: () => _controller.removeFolder(folder.path),
              ),
            ),
            KitSettingsSegmentedRow<DockStackMode>(
              label: _t('${folder.label}: View as', '${folder.label}：展开方式'),
              value: folder.view,
              options: <KitSegmentOption<DockStackMode>>[
                KitSegmentOption<DockStackMode>(
                  value: DockStackMode.auto,
                  label: _t('Auto', '自动'),
                ),
                KitSegmentOption<DockStackMode>(
                  value: DockStackMode.fan,
                  label: _t('Fan', '扇状'),
                ),
                KitSegmentOption<DockStackMode>(
                  value: DockStackMode.grid,
                  label: _t('Grid', '网格'),
                ),
                KitSegmentOption<DockStackMode>(
                  value: DockStackMode.list,
                  label: _t('List', '列表'),
                ),
              ],
              onChanged: (v) => _controller.setFolderView(folder.path, v),
            ),
            KitSettingsSegmentedRow<DockStackSortMode>(
              label: _t('${folder.label}: Sort by', '${folder.label}：排序方式'),
              value: folder.sort,
              options: <KitSegmentOption<DockStackSortMode>>[
                KitSegmentOption<DockStackSortMode>(
                  value: DockStackSortMode.name,
                  label: _t('Name', '名称'),
                ),
                KitSegmentOption<DockStackSortMode>(
                  value: DockStackSortMode.added,
                  label: _t('Added', '添加'),
                ),
                KitSegmentOption<DockStackSortMode>(
                  value: DockStackSortMode.modified,
                  label: _t('Modified', '修改'),
                ),
                KitSegmentOption<DockStackSortMode>(
                  value: DockStackSortMode.kind,
                  label: _t('Kind', '种类'),
                ),
                if (folder.sort == DockStackSortMode.manual)
                  KitSegmentOption<DockStackSortMode>(
                    value: DockStackSortMode.manual,
                    label: _t('Custom', '自定'),
                  ),
              ],
              onChanged: (v) => _controller.setFolderSort(folder.path, v),
            ),
            KitSettingsToggle(
              label: _t('${folder.label}: Display as stack', '${folder.label}：显示为叠放'),
              value: folder.stacked,
              onChanged: (v) => _controller.setFolderStacked(folder.path, v),
            ),
          ],
          for (final file in settings.files)
            KitSettingsRow(
              leading: Icon(
                stackFileIcon(file.path),
                size: 18,
                color: stackFileColor(file.path),
              ),
              label: file.label,
              note: file.path,
              trailing: KitSettingsButton(
                label: _t('Remove', '移除'),
                danger: true,
                onTap: () => _controller.removeFile(file.path),
              ),
            ),
          KitSettingsActionRow(
            icon: Icons.create_new_folder_outlined,
            label: _t('Choose folder with system dialog…', '通过系统对话框选择文件夹…'),
            onTap: () async {
              final picked = await DockFilePicker.pickFolder(
                chinese: _zh,
                initialDirectory: _home(),
              );
              if (!mounted) return;
              if (picked != null) {
                await _controller.addFolder(
                  DockFolder(
                    path: picked,
                    label: DockFilePicker.displayLabel(picked),
                  ),
                );
              } else {
                _rebuild(() {
                  _browsePath = _home();
                  _showHidden = false;
                });
              }
            },
          ),
          KitSettingsActionRow(
            icon: Icons.note_add_outlined,
            label: _t('Choose file with system dialog…', '通过系统对话框选择文件…'),
            onTap: () async {
              final picked = await DockFilePicker.pickFile(
                chinese: _zh,
                initialDirectory: _home(),
              );
              if (!mounted) return;
              if (picked != null) {
                await _controller.addFile(
                  DockFile(
                    path: picked,
                    label: DockFilePicker.displayLabel(picked),
                  ),
                );
              } else {
                _rebuild(() {
                  _browsePath = _home();
                  _showHidden = false;
                });
              }
            },
          ),
          KitSettingsActionRow(
            icon: Icons.folder_open_outlined,
            label: _t('Browse folders & files inline…', '在设置内浏览文件夹与文件…'),
            onTap: () => _rebuild(() {
              _browsePath = _home();
              _showHidden = false;
            }),
          ),
        ],
      ),
      _buildAppGroupsSection(context, settings),
      _buildCustomShortcutsSection(context, settings),
      KitSettingsSection(
        title: _t('Reset', '重置'),
        note: _t(
          'Restores Dock visibility, clicks, style and layout to defaults while keeping your pinned apps and folders.',
          '将程序坞的显示、交互、样式与布局恢复默认，同时保留你固定的应用与文件夹。',
        ),
        children: <Widget>[
          KitSettingsRow(
            label: _t('Restore Dock Defaults', '恢复程序坞默认设置'),
            trailing: KitSettingsButton(
              label: _t('Restore Defaults', '恢复默认'),
              danger: true,
              onTap: () => _controller.resetAllDefaults(),
            ),
          ),
        ],
      ),
    ];
  }

  void _openGroupComposer([DockAppGroup? existing]) {
    _rebuild(() {
      _editingGroupId = existing?.id;
      _groupNameController.text = existing?.name ?? '';
      _groupDraftApps
        ..clear()
        ..addAll(existing?.appIds ?? const <String>[]);
      _groupComposerOpen = true;
    });
  }

  void _saveGroupComposer() {
    final name = _groupNameController.text.trim();
    if (name.isEmpty) return;
    final id =
        _editingGroupId ??
        'group_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';
    _controller.upsertAppGroup(
      DockAppGroup(
        id: id,
        name: name,
        appIds: _groupDraftApps.toList(growable: false),
      ),
    );
    _rebuild(() {
      _groupComposerOpen = false;
      _editingGroupId = null;
      _groupNameController.clear();
      _groupDraftApps.clear();
    });
  }

  Widget _buildAppGroupsSection(BuildContext context, DockSettings settings) {
    final theme = context.shellTheme;
    final accent = KitStyle.of(context).accent(theme);
    return KitSettingsSection(
      title: _t('App Folders', '应用分组文件夹'),
      note: _t(
        'Group multiple apps into a single 2×2 Dock folder tile that expands into a grid on tap.',
        '将多个应用归拢为一个 2×2 缩略图标分组，点击展开应用网格。',
      ),
      children: <Widget>[
        if (settings.appGroups.isEmpty && !_groupComposerOpen)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Text(
              _t('No app folders yet.', '还没有应用分组文件夹。'),
              style: KitSettingsType.caption(context),
            ),
          ),
        for (final group in settings.appGroups)
          KitSettingsRow(
            leading: Icon(Icons.apps_rounded, size: 18, color: accent),
            label: group.name,
            note: _t(
              '${group.appIds.length} apps',
              '${group.appIds.length} 个应用',
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                KitSettingsButton(
                  label: _t('Edit', '编辑'),
                  onTap: () => _openGroupComposer(group),
                ),
                const SizedBox(width: 6),
                KitSettingsButton(
                  label: _t('Remove', '移除'),
                  danger: true,
                  onTap: () {
                    if (_editingGroupId == group.id) {
                      _rebuild(() {
                        _groupComposerOpen = false;
                        _editingGroupId = null;
                      });
                    }
                    _controller.removeAppGroup(group.id);
                  },
                ),
              ],
            ),
          ),
        if (_groupComposerOpen)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  _editingGroupId == null
                      ? _t('New App Folder', '新建应用分组')
                      : _t('Edit App Folder', '编辑应用分组'),
                  style: KitSettingsType.caption(context),
                ),
                const SizedBox(height: 8),
                KitSettingsTextField(
                  controller: _groupNameController,
                  hint: _t('Folder name (e.g. Productivity)', '分组名称（如 效率工具）'),
                  autofocus: true,
                  maxLength: 40,
                  onSubmitted: _saveGroupComposer,
                ),
                const SizedBox(height: 10),
                Text(
                  _t('Select pinned apps to include:', '选择要放入分组的已固定应用：'),
                  style: KitSettingsType.caption(context),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final pin in settings.pinned)
                      KitSettingsChip(
                        label: pin.name,
                        selected: _groupDraftApps.contains(pin.id),
                        onTap: () => _rebuild(() {
                          if (!_groupDraftApps.remove(pin.id)) {
                            _groupDraftApps.add(pin.id);
                          }
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    KitSettingsButton(
                      label: _t('Cancel', '取消'),
                      onTap: () => _rebuild(() {
                        _groupComposerOpen = false;
                        _editingGroupId = null;
                      }),
                    ),
                    const SizedBox(width: 8),
                    KitSettingsButton(
                      label: _editingGroupId == null
                          ? _t('Create Folder', '创建分组')
                          : _t('Save', '保存'),
                      primary: true,
                      onTap: _saveGroupComposer,
                    ),
                  ],
                ),
              ],
            ),
          )
        else
          KitSettingsActionRow(
            icon: Icons.create_new_folder_outlined,
            label: _t('Create app folder…', '新建应用分组文件夹…'),
            onTap: () => _openGroupComposer(),
          ),
      ],
    );
  }

  void _openShortcutComposer([DockCustomShortcut? existing]) {
    _rebuild(() {
      _editingShortcutId = existing?.id;
      _shortcutLabelController.text = existing?.label ?? '';
      _shortcutCommandController.text = existing?.command ?? '';
      _shortcutIcon = existing?.iconName ?? 'terminal';
      _shortcutIsUrl = existing?.isUrl ?? false;
      _shortcutComposerOpen = true;
    });
  }

  void _saveShortcutComposer() {
    final cmd = _shortcutCommandController.text.trim();
    if (cmd.isEmpty) return;
    final label = _shortcutLabelController.text.trim().isEmpty
        ? cmd
        : _shortcutLabelController.text.trim();
    final id =
        _editingShortcutId ??
        'shortcut_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';
    _controller.addCustomShortcut(
      DockCustomShortcut(
        id: id,
        label: label,
        command: cmd,
        iconName: _shortcutIcon,
        isUrl: _shortcutIsUrl,
      ),
    );
    _rebuild(() {
      _shortcutComposerOpen = false;
      _editingShortcutId = null;
      _shortcutLabelController.clear();
      _shortcutCommandController.clear();
    });
  }

  Widget _buildCustomShortcutsSection(
    BuildContext context,
    DockSettings settings,
  ) {
    final theme = context.shellTheme;
    const iconOptions = <(String id, String en, String zh)>[
      ('terminal', 'Terminal', '终端'),
      ('globe', 'Web / URL', '网页'),
      ('code', 'Code', '代码'),
      ('bolt', 'Script', '脚本'),
      ('folder', 'Folder', '目录'),
      ('play', 'Run', '运行'),
      ('settings', 'Tool', '工具'),
      ('screenshot', 'Capture', '截图'),
      ('music', 'Media', '媒体'),
      ('search', 'Search', '搜索'),
    ];
    return KitSettingsSection(
      title: _t('Custom Shortcuts', '自定义快捷方式'),
      note: _t(
        'Pin shell commands, scripts, or web URLs directly onto the Dock.',
        '将终端命令、脚本或网页链接直接固定到程序坞。',
      ),
      children: <Widget>[
        if (settings.customShortcuts.isEmpty && !_shortcutComposerOpen)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Text(
              _t('No custom shortcuts yet.', '还没有自定义快捷方式。'),
              style: KitSettingsType.caption(context),
            ),
          ),
        for (final shortcut in settings.customShortcuts)
          KitSettingsRow(
            leading: Icon(
              shortcut.isUrl && shortcut.iconName == 'terminal'
                  ? Icons.public_rounded
                  : dockShortcutIcon(shortcut.iconName),
              size: 18,
              color: KitStyle.of(context).accent(theme),
            ),
            label: shortcut.label,
            note: shortcut.isUrl
                ? 'URL: ${shortcut.command}'
                : shortcut.command,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                KitSettingsButton(
                  label: _t('Edit', '编辑'),
                  onTap: () => _openShortcutComposer(shortcut),
                ),
                const SizedBox(width: 6),
                KitSettingsButton(
                  label: _t('Remove', '移除'),
                  danger: true,
                  onTap: () {
                    if (_editingShortcutId == shortcut.id) {
                      _rebuild(() {
                        _shortcutComposerOpen = false;
                        _editingShortcutId = null;
                      });
                    }
                    _controller.removeCustomShortcut(shortcut.id);
                  },
                ),
              ],
            ),
          ),
        if (_shortcutComposerOpen)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  _editingShortcutId == null
                      ? _t('New Shortcut', '新建快捷方式')
                      : _t('Edit Shortcut', '编辑快捷方式'),
                  style: KitSettingsType.caption(context),
                ),
                const SizedBox(height: 8),
                KitSettingsTextField(
                  controller: _shortcutLabelController,
                  hint: _t('Label (e.g. Terminal)', '名称（如 终端）'),
                  autofocus: true,
                  maxLength: 60,
                  onSubmitted: _saveShortcutComposer,
                ),
                const SizedBox(height: 8),
                KitSettingsTextField(
                  controller: _shortcutCommandController,
                  hint: _t(
                    'Command or URL (e.g. foot, https://...)',
                    '命令或网址（如 foot、https://…）',
                  ),
                  autofocus: false,
                  maxLength: 240,
                  onSubmitted: _saveShortcutComposer,
                ),
                const SizedBox(height: 8),
                KitSettingsToggle(
                  label: _t('Open as web URL / path', '作为网址或路径打开'),
                  value: _shortcutIsUrl,
                  onChanged: (v) => _rebuild(() {
                    _shortcutIsUrl = v;
                    if (v && _shortcutIcon == 'terminal') {
                      _shortcutIcon = 'globe';
                    }
                  }),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final entry in iconOptions)
                      KitSettingsChip(
                        label: _t(entry.$2, entry.$3),
                        icon: dockShortcutIcon(entry.$1),
                        selected: _shortcutIcon == entry.$1,
                        onTap: () => _rebuild(() => _shortcutIcon = entry.$1),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    KitSettingsButton(
                      label: _t('Cancel', '取消'),
                      onTap: () => _rebuild(() {
                        _shortcutComposerOpen = false;
                        _editingShortcutId = null;
                      }),
                    ),
                    const SizedBox(width: 8),
                    KitSettingsButton(
                      label: _editingShortcutId == null
                          ? _t('Add Shortcut', '添加快捷方式')
                          : _t('Save', '保存'),
                      primary: true,
                      onTap: _saveShortcutComposer,
                    ),
                  ],
                ),
              ],
            ),
          )
        else
          KitSettingsActionRow(
            icon: Icons.add_circle_outline_rounded,
            label: _t('Add custom command or URL…', '添加自定义命令或网址…'),
            onTap: () => _openShortcutComposer(),
          ),
      ],
    );
  }

  Widget _buildBrowser(BuildContext context) {
    final theme = context.shellTheme;
    final colors = theme.colors;
    final path = _browsePath ?? _home();
    final directories = DockExtras.listDirectories(path);
    final visible = <String>[
      for (final directory in directories)
        if (_showHidden || !_basename(directory).startsWith('.')) directory,
    ];
    final files = DockExtras.listFiles(path, hidden: _showHidden);
    final parent = _parentOf(path);
    final browserPresets = DockExtras.presetFolders();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 10),
          child: Row(
            children: <Widget>[
              KitSettingsButton(
                label: _t('Back', '返回'),
                icon: Icons.arrow_back_rounded,
                onTap: () => _rebuild(() => _browsePath = null),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  path,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KitSettingsType.caption(context),
                ),
              ),
              const SizedBox(width: 12),
              KitSettingsButton(
                label: _t('Add this folder', '添加此文件夹'),
                icon: Icons.add_rounded,
                primary: true,
                onTap: () {
                  final label = folderLabel(
                    path,
                    home: _home(),
                    homeLabel: _t('Home', '主目录'),
                  );
                  _controller.addFolder(DockFolder(path: path, label: label));
                  _rebuild(() => _browsePath = null);
                },
              ),
            ],
          ),
        ),
        SizedBox(height: 1, child: ColoredBox(color: colors.hairline)),
        Expanded(
          child: KitSettingsScrollView(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 24),
            children: <Widget>[
              if (browserPresets.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      for (final preset in browserPresets)
                        KitSettingsChip(
                          label: _t(preset.en, preset.zh),
                          icon: Icons.folder_special_outlined,
                          selected:
                              normalizeFolderPath(path) ==
                              normalizeFolderPath(preset.path),
                          onTap: () => _rebuild(() => _browsePath = preset.path),
                        ),
                    ],
                  ),
                ),
              KitSettingsSection(
                children: <Widget>[
                  KitSettingsToggle(
                    label: _t('Show hidden items', '显示隐藏项'),
                    value: _showHidden,
                    onChanged: (v) => _rebuild(() => _showHidden = v),
                  ),
                  if (parent != null)
                    KitSettingsActionRow(
                      icon: Icons.drive_file_move_outline,
                      label: '..',
                      onTap: () => _rebuild(() => _browsePath = parent),
                    ),
                  for (final directory in visible)
                    KitSettingsActionRow(
                      icon: Icons.folder_outlined,
                      label: _basename(directory),
                      onTap: () => _rebuild(() => _browsePath = directory),
                    ),
                  for (final file in files)
                    KitSettingsRow(
                      leading: Icon(
                        stackFileIcon(file),
                        size: 16,
                        color: stackFileColor(file),
                      ),
                      label: _basename(file),
                      onTap: () {
                        _controller.addFile(
                          DockFile(path: file, label: _basename(file)),
                        );
                        _rebuild(() => _browsePath = null);
                      },
                      trailing: Pressable(
                        onTap: () {
                          _controller.addFile(
                            DockFile(path: file, label: _basename(file)),
                          );
                          _rebuild(() => _browsePath = null);
                        },
                        child: Text(
                          _t('Add', '添加'),
                          style: KitSettingsType.caption(
                            context,
                            color: KitStyle.of(context).accent(theme),
                          ).copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  if (visible.isEmpty && files.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 28,
                      ),
                      child: Text(
                        _t(
                          'No folders or files here.',
                          '这里没有可添加的子文件夹或文件。',
                        ),
                        textAlign: TextAlign.center,
                        style: KitSettingsType.caption(context),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  static String _basename(String path) {
    final trimmed = path.length > 1 && path.endsWith('/')
        ? path.substring(0, path.length - 1)
        : path;
    final index = trimmed.lastIndexOf('/');
    if (index < 0) return trimmed;
    final name = trimmed.substring(index + 1);
    return name.isEmpty ? '/' : name;
  }

  static String? _parentOf(String path) {
    if (path == '/' || path.isEmpty) return null;
    final trimmed = path.length > 1 && path.endsWith('/')
        ? path.substring(0, path.length - 1)
        : path;
    final index = trimmed.lastIndexOf('/');
    if (index <= 0) return '/';
    return trimmed.substring(0, index);
  }
}
