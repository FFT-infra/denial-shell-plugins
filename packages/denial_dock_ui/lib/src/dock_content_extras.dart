part of 'dock_settings_panel.dart';

extension _DockContentExtras on _DockSettingsPanelState {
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
