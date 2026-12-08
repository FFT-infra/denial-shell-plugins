part of 'dock_container.dart';

/// Context menu layout and action builder for [_DockContainerState].
extension _DockContainerMenu on _DockContainerState {
  Future<void> _pickAndPinFolder({required bool chinese}) async {
    final provider = await DockFilePicker.findProvider();
    if (provider == null) {
      if (mounted) _openSettings(pageId: 'dock.content');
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
      if (mounted) _openSettings(pageId: 'dock.content');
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
    final pack = PresetDockSystemMenuPacks.resolve(arch);
    final menuData = DockSystemMenuData(
      fromLauncher: _menuFromLauncher,
      autoHideOn: smart,
      magnificationOn: magnifies,
      position: _position,
      arranging: _arranging,
      dockShape: _look.shape,
      monitorId: widget.monitorId,
      aboutSupported: KitRequests.answered,
      onCloseMenu: _closeDockMenu,
      onOpenAbout: () {
        _closeDockMenu();
        KitRequests.send(KitRequests.about, monitorId: widget.monitorId);
      },
      onOpenSystemSettings: () {
        _closeDockMenu();
        ref
            .read(denialBridgeProvider)
            .launchApplication(kitSystemSettingsCommand());
      },
      onOpenDesktopSettings: () => _openSettings(page: null),
      onToggleAutoHide: () {
        _closeDockMenu();
        unawaited(
          setDockInstanceAutoHide(
            ref,
            widget.surfaceId,
            smart ? DockVisibilityMode.always : DockVisibilityMode.smart,
            surface: widget.surface,
          ),
        );
      },
      onToggleMagnification: () {
        _closeDockMenu();
        unawaited(
          setDockInstanceMagnification(
            ref,
            widget.surfaceId,
            magnification: !magnifies,
            surface: widget.surface,
          ),
        );
      },
      onSetPosition: (option) {
        _closeDockMenu();
        unawaited(
          setDockInstancePosition(
            ref,
            widget.surfaceId,
            option,
            surface: widget.surface,
          ),
        );
      },
      onToggleArrange: () {
        _closeDockMenu();
        _toggleArranging();
      },
      onPickFolder: () {
        _closeDockMenu();
        unawaited(_pickAndPinFolder(chinese: chinese));
      },
      onPickFile: () {
        _closeDockMenu();
        unawaited(_pickAndPinFile(chinese: chinese));
      },
      onToggleEditMode: () {
        _closeDockMenu();
        kitDesktopEditSelected.value = 'dock';
        KitRequests.send(
          KitRequests.editDesktopMode,
          monitorId: widget.monitorId,
        );
      },
      onOpenDockSettings: _openSettings,
    );
    final maxWidth = math.max(0.0, visible.width - 16);
    final fitWidth = measureDockSystemMenuWidth(
      context,
      spec: pack.spec,
      data: menuData,
      minWidth: arch == KitShellArchetype.macos ? 156 : 186,
      maxWidth: math.min(268.0, maxWidth),
    );
    final width = math.min(fitWidth, maxWidth);
    final placement = dockMenuAnchor(
      anchor: menuAnchorRect,
      output: visible,
      width: width,
      position: _position,
    );
    if (placement == null) return const SizedBox.shrink();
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
                      child: DeclarativeDockSystemMenu(
                        spec: pack.spec,
                        data: menuData,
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
