part of 'dock_container.dart';

/// Context menu layout and action builder for [_DockContainerState].
extension _DockContainerMenu on _DockContainerState {
  Future<void> _pickAndPinFolder({required bool chinese}) async {
    final provider = await DockFilePicker.findProvider();
    if (provider == null) {
      if (mounted) _openSettings(pageId: 'dock.items');
      return;
    }
    final picked = await DockFilePicker.pickFolder(chinese: chinese);
    if (!mounted || picked == null) return;
    await ref
        .read(dockSettingsProvider.notifier)
        .addFolder(
          DockFolder(
            path: picked,
            label: DockFilePicker.displayLabel(picked),
          ),
        );
  }

  Future<void> _pickAndPinFile({required bool chinese}) async {
    final provider = await DockFilePicker.findProvider();
    if (provider == null) {
      if (mounted) _openSettings(pageId: 'dock.items');
      return;
    }
    final picked = await DockFilePicker.pickFile(chinese: chinese);
    if (!mounted || picked == null) return;
    await ref
        .read(dockSettingsProvider.notifier)
        .addFile(
          DockFile(
            path: picked,
            label: DockFilePicker.displayLabel(picked),
          ),
        );
  }

  Widget _buildDockMenu(BuildContext context, OverlayChildLayoutInfo layout) {
    final chinese = Localizations.localeOf(context).languageCode == 'zh';
    final anchor = MatrixUtils.transformRect(
      layout.childPaintTransform,
      Offset.zero & layout.childSize,
    );
    final scene = Offset.zero & layout.overlaySize;
    final onOutput = anchor.intersect(scene);
    final visible = onOutput.isEmpty ? scene : onOutput;
    final width = math.min(
      dockLookMetrics.menuWidth,
      math.max(0.0, visible.width - 16),
    );
    final capsuleTopScene = anchor.top + _surfaceHeight - _capsuleFar;
    final capsuleBottomTopScene = anchor.top + _capsuleFar;
    final capsuleLeftScene = _position == DockPosition.right
        ? anchor.left + _surfaceWidth - _capsuleFar
        : anchor.left + _capsuleCross;
    final capsuleRightScene = _position == DockPosition.right
        ? anchor.left + _surfaceWidth - _capsuleCross
        : anchor.left + _capsuleFar;
    final menuAnchorRect = switch (_position) {
      DockPosition.bottom => Rect.fromLTWH(
        anchor.left + _menuAnchor,
        capsuleTopScene,
        1,
        1,
      ),
      DockPosition.top => Rect.fromLTWH(
        anchor.left + _menuAnchor,
        capsuleBottomTopScene,
        1,
        1,
      ),
      DockPosition.left => Rect.fromLTWH(
        capsuleRightScene,
        anchor.top + _menuAnchor,
        0,
        0,
      ),
      DockPosition.right => Rect.fromLTWH(
        capsuleLeftScene,
        anchor.top + _menuAnchor,
        0,
        0,
      ),
    };
    final placement = dockMenuAnchor(
      anchor: menuAnchorRect,
      output: visible,
      width: width,
      position: _position,
    );
    if (placement == null) return const SizedBox.shrink();
    final smart = _settings.visibility == DockVisibilityMode.smart;
    final magnifies = _fit.magnify;
    final maxHeight = switch (_position) {
      DockPosition.bottom => math.max(0.0, capsuleTopScene - visible.top - 16),
      DockPosition.top =>
        math.max(0.0, visible.bottom - capsuleBottomTopScene - 16),
      DockPosition.left || DockPosition.right =>
        math.max(0.0, visible.height - 16),
    };
    final arch = KitStyle.of(context).archetype;
    final settingsLabel =
        _look.shape == DockShape.bar || arch == KitShellArchetype.windows
        ? (chinese ? '任务栏设置…' : 'Taskbar Settings…')
        : arch == KitShellArchetype.plasma
        ? (chinese ? '面板设置…' : 'Panel Settings…')
        : (chinese ? '程序坞设置…' : 'Dock Settings…');
    return ShellInputRegion(
      debugLabel: 'Dock menu',
      pointerPolicy: ShellPointerPolicy.fullScene,
      keyboardPolicy: ShellKeyboardPolicy.capture,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): _closeDockMenu,
        },
        child: Focus(
          autofocus: true,
          child: Stack(
            children: [
              Positioned.fill(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (event) {
                    if (event.buttons == kSecondaryMouseButton &&
                        _menuFromLauncher &&
                        _isGlobalPointInCapsule(event.position)) {
                      return;
                    }
                    DockOverlayDismissTracker.record(event.position);
                    _closeDockMenu();
                  },
                  child: const ColoredBox(color: Color(0x00000000)),
                ),
              ),
              DockMenuLayer(
                anchor: placement,
                overlaySize: layout.overlaySize,
                child: DockMenuPanel(
                  radius: dockMenuRadius(context),
                  maxHeight: maxHeight,
                  tail: _look.shape == DockShape.bar
                      ? DockMenuTail.none
                      : placement.tail,
                  tailAlignment: placement.tailAlignment,
                  child: SingleChildScrollView(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // The launcher's icon stands in for the system
                          // menu, so its menu leads with that menu's entries.
                          // The about box belongs to another plugin and is
                          // asked for by name; without a listener the row
                          // would do nothing, so it is left out.
                          if (_menuFromLauncher) ...[
                            if (KitRequests.answered)
                              DockMenuRow(
                                icon: Icons.info_outline,
                                label: chinese ? '关于本机' : 'About This System',
                                onTap: () {
                                  _closeDockMenu();
                                  KitRequests.send(
                                    KitRequests.about,
                                    monitorId: widget.monitorId,
                                  );
                                },
                              ),
                            DockMenuRow(
                              icon: Icons.settings_outlined,
                              label: chinese ? '系统设置…' : 'System Settings…',
                              onTap: () {
                                _closeDockMenu();
                                ref
                                    .read(denialBridgeProvider)
                                    .launchApplication(
                                      kitSystemSettingsCommand(),
                                    );
                              },
                            ),
                            DockMenuRow(
                              icon: Icons.dashboard_customize_outlined,
                              label: chinese ? '桌面设置…' : 'Desktop Settings…',
                              onTap: () => _openSettings(page: null),
                            ),
                            const DockMenuSeparator(),
                          ],
                          DockMenuRow(
                            icon: smart
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            label: smart
                                ? (chinese ? '关闭隐藏' : 'Turn Hiding Off')
                                : (chinese ? '启用隐藏' : 'Turn Hiding On'),
                            onTap: () {
                              _closeDockMenu();
                              unawaited(
                                ref
                                    .read(dockSettingsProvider.notifier)
                                    .setVisibility(
                                      smart
                                          ? DockVisibilityMode.always
                                          : DockVisibilityMode.smart,
                                    ),
                              );
                            },
                          ),
                          DockMenuRow(
                            icon: magnifies ? Icons.zoom_out : Icons.zoom_in,
                            label: magnifies
                                ? (chinese ? '关闭放大' : 'Turn Magnification Off')
                                : (chinese ? '开启放大' : 'Turn Magnification On'),
                            onTap: () {
                              _closeDockMenu();
                              unawaited(
                                ref
                                    .read(dockSettingsProvider.notifier)
                                    .setMagnification(
                                      magnification: !magnifies,
                                    ),
                              );
                            },
                          ),
                          const DockMenuSeparator(),
                          DockMenuSubmenuRow(
                            icon: Icons.open_with,
                            label: chinese ? '置于屏幕上的位置' : 'Position on Screen',
                            submenu: (context) => Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (final option in DockPosition.values)
                                  DockMenuRow(
                                    icon: switch (option) {
                                      DockPosition.left =>
                                        Icons.align_horizontal_left,
                                      DockPosition.bottom =>
                                        Icons.vertical_align_bottom,
                                      DockPosition.top =>
                                        Icons.vertical_align_top,
                                      DockPosition.right =>
                                        Icons.align_horizontal_right,
                                    },
                                    label: switch (option) {
                                      DockPosition.left =>
                                        chinese ? '左边' : 'Left',
                                      DockPosition.bottom =>
                                        chinese ? '底部' : 'Bottom',
                                      DockPosition.top =>
                                        chinese ? '顶部' : 'Top',
                                      DockPosition.right =>
                                        chinese ? '右边' : 'Right',
                                    },
                                    selected: _position == option,
                                    onTap: () {
                                      _closeDockMenu();
                                      unawaited(
                                        ref
                                            .read(dockSettingsProvider.notifier)
                                            .setPosition(option),
                                      );
                                    },
                                  ),
                              ],
                            ),
                          ),
                          const DockMenuSeparator(),
                          DockMenuRow(
                            icon: _arranging
                                ? Icons.check_rounded
                                : Icons.drag_indicator_rounded,
                            label: _arranging
                                ? (chinese ? '完成图标排列' : 'Done Arranging')
                                : (chinese ? '排列图标' : 'Arrange Icons'),
                            onTap: () {
                              _closeDockMenu();
                              _toggleArranging();
                            },
                          ),
                          const DockMenuSeparator(),
                          DockMenuRow(
                            icon: Icons.create_new_folder_outlined,
                            label: chinese
                                ? '添加文件夹到程序坞…'
                                : 'Add Folder to Dock…',
                            onTap: () {
                              _closeDockMenu();
                              unawaited(_pickAndPinFolder(chinese: chinese));
                            },
                          ),
                          DockMenuRow(
                            icon: Icons.note_add_outlined,
                            label: chinese
                                ? '添加文件到程序坞…'
                                : 'Add File to Dock…',
                            onTap: () {
                              _closeDockMenu();
                              unawaited(_pickAndPinFile(chinese: chinese));
                            },
                          ),
                          const DockMenuSeparator(),
                          for (final binding
                              in kitContextMenuActions.forSurface('dock'))
                            Builder(
                              builder: (context) {
                                final isCustomCmd =
                                    binding.actionId == 'custom.command' &&
                                    binding.arg != null &&
                                    binding.arg!.trim().isNotEmpty;
                                final parsedCmd = isCustomCmd
                                    ? parseKitContextMenuCommand(binding.arg!)
                                    : null;
                                final spec = kitActions.byId(binding.actionId);
                                final label = parsedCmd != null
                                    ? parsedCmd.label
                                    : (spec != null
                                          ? spec.label(chinese: chinese)
                                          : (binding.arg ?? binding.actionId));
                                return DockMenuRow(
                                  icon: Icons.bolt_outlined,
                                  label: label,
                                  onTap: () {
                                    _closeDockMenu();
                                    unawaited(
                                      parsedCmd != null &&
                                              parsedCmd.command.isNotEmpty
                                          ? runDetached('sh', <String>[
                                              '-c',
                                              parsedCmd.command,
                                            ])
                                          : kitActions.invokeBinding(
                                              binding,
                                              monitorId: widget.monitorId,
                                            ),
                                    );
                                  },
                                );
                              },
                            ),
                          if (kitContextMenuActions
                              .forSurface('dock')
                              .isNotEmpty)
                            const DockMenuSeparator(),
                          DockMenuRow(
                            icon: Icons.edit_outlined,
                            label: kitDesktopEditMode.value
                                ? (chinese ? '退出桌面编辑模式' : 'Exit Edit Mode')
                                : (chinese
                                      ? '编辑桌面布局…'
                                      : 'Edit Desktop Layout…'),
                            onTap: () {
                              _closeDockMenu();
                              kitDesktopEditSelected.value = 'dock';
                              KitRequests.send(
                                KitRequests.editDesktopMode,
                                monitorId: widget.monitorId,
                              );
                            },
                          ),
                          DockMenuRow(
                            icon: Icons.tune,
                            label: settingsLabel,
                            onTap: _openSettings,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
