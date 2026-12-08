part of '../mod_renderer.dart';

extension _KitModRendererOverlay on _KitModRendererState {
  void _dismissPopover() {
    _popoverEntry?.remove();
    _popoverEntry = null;
    _openPopoverNodeId = null;
  }

  void _togglePopover(KitModNode node, Map<String, Object?> ctx) {
    if (_openPopoverNodeId == node.id) {
      _dismissPopover();
      return;
    }
    _dismissPopover();
    final content = node.popoverContent;
    if (content == null) return;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    final link = _popoverLinks.putIfAbsent(node.id, LayerLink.new);
    final box = context.findRenderObject() as RenderBox?;
    final origin = box != null && box.hasSize
        ? box.localToGlobal(Offset.zero)
        : Offset.zero;
    final placeAbove = origin.dy > 320;
    _openPopoverNodeId = node.id;
    _popoverEntry = OverlayEntry(
      builder: (overlayCtx) {
        final theme = overlayCtx.shellTheme;
        final style = KitStyle.of(overlayCtx);
        return Stack(
          children: <Widget>[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _dismissPopover,
                child: const SizedBox.expand(),
              ),
            ),
            CompositedTransformFollower(
              link: link,
              showWhenUnlinked: false,
              targetAnchor: placeAbove
                  ? Alignment.topCenter
                  : Alignment.bottomCenter,
              followerAnchor: placeAbove
                  ? Alignment.bottomCenter
                  : Alignment.topCenter,
              offset: Offset(0, placeAbove ? -8 : 8),
              child: DefaultTextStyle(
                style: TextStyle(
                  color: theme.colors.textPrimary,
                  decoration: TextDecoration.none,
                ),
                child: GlassCard(
                  radius: style.corner(16),
                  tier: KitTier.popover,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 160,
                      maxWidth: 320,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: _buildNode(
                        overlayCtx,
                        content,
                        _buildEvalContext(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
    overlay.insert(_popoverEntry!);
  }

  CrossAxisAlignment _crossAlign(String align) => switch (align) {
    'center' => CrossAxisAlignment.center,
    'end' => CrossAxisAlignment.end,
    'stretch' => CrossAxisAlignment.stretch,
    _ => CrossAxisAlignment.start,
  };

  MainAxisAlignment _mainAlign(String align) => switch (align) {
    'center' => MainAxisAlignment.center,
    'end' => MainAxisAlignment.end,
    _ => MainAxisAlignment.start,
  };

  Widget _wrapSelectionAndAction(
    BuildContext context,
    KitModNode node,
    Map<String, Object?> ctx,
    Widget child,
  ) => wrapKitModSelectionAndAction(
    context,
    spec: widget.spec,
    node: node,
    ctx: ctx,
    child: child,
    interactive: widget.interactive,
    selectedNodeId: widget.selectedNodeId,
    onSelectNode: widget.onSelectNode,
    editorNodeWrapper: widget.editorNodeWrapper,
    onOpenPopover: node.popoverContent != null
        ? () => _togglePopover(node, ctx)
        : null,
    surfaceId: _surfaceId,
    outputName: _outputName,
    monitorId: _monitorId,
  );
}
