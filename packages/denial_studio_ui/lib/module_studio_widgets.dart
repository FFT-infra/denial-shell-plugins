part of 'module_studio.dart';

class _SavedModuleRow extends StatelessWidget {
  const _SavedModuleRow({
    required this.spec,
    required this.onEdit,
    required this.onDuplicate,
    required this.onCopyJson,
    required this.onDelete,
  });

  final KitModSpec spec;
  final VoidCallback onEdit;
  final VoidCallback onDuplicate;
  final VoidCallback onCopyJson;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final hostsText = spec.hosts
        .map((h) => zh ? h.zhLabel : h.label)
        .join(', ');
    return KitSettingsRow(
      leading: Icon(
        kitModIconForName(spec.icon),
        size: 18,
        color: KitStyle.of(context).accent(context.shellTheme),
      ),
      label: spec.name,
      note: hostsText,
      onTap: onEdit,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          KitSettingsButton(
            label: zh ? '编辑' : 'Edit',
            primary: true,
            onTap: onEdit,
          ),
          const SizedBox(width: 6),
          KitSettingsButton(
            label: zh ? '复制' : 'Clone',
            onTap: onDuplicate,
          ),
          const SizedBox(width: 6),
          KitSettingsButton(
            label: 'JSON',
            onTap: onCopyJson,
          ),
          const SizedBox(width: 6),
          KitSettingsButton(
            label: zh ? '删除' : 'Delete',
            onTap: onDelete,
          ),
        ],
      ),
    );
  }
}

class _BlueprintCard extends StatelessWidget {
  const _BlueprintCard({required this.spec, required this.onClone});

  final KitModSpec spec;
  final VoidCallback onClone;

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final host = spec.hosts.isNotEmpty ? spec.hosts.first : KitModHost.widget;
    final hostsLabel = spec.hosts
        .map((h) => zh ? h.zhLabel : h.label)
        .join(' / ');

    return GlassCard(
      radius: style.corner(14),
      fill: theme.colors.textPrimary.withValues(
        alpha: theme.brightness == Brightness.dark ? 0.06 : 0.04,
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  kitModIconForName(spec.icon),
                  size: 16,
                  color: style.accent(theme),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    spec.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KitSettingsType.rowLabel(context),
                  ),
                ),
                Text(
                  hostsLabel,
                  style: KitSettingsType.note(context),
                ),
              ],
            ),
            if (spec.description.isNotEmpty) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                spec.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: KitSettingsType.caption(context),
              ),
            ],
            const SizedBox(height: 10),
            Container(
              height: 82,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: theme.colors.panelBackground.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(style.corner(10)),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: KitModRenderer(
                  spec: spec,
                  host: host,
                  useMockData: true,
                  interactive: false,
                  compactPreview: host == KitModHost.bar,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: KitSettingsButton(
                label: zh ? '克隆并编辑' : 'Clone & Edit',
                icon: Icons.auto_fix_high_rounded,
                primary: true,
                onTap: onClone,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DataSourceRow extends StatefulWidget {
  const _DataSourceRow({
    required this.source,
    required this.onChanged,
    required this.onRemove,
  });

  final KitModDataSource source;
  final ValueChanged<KitModDataSource> onChanged;
  final VoidCallback onRemove;

  @override
  State<_DataSourceRow> createState() => _DataSourceRowState();
}

class _DataSourceRowState extends State<_DataSourceRow> {
  late final TextEditingController _cmdCtrl = TextEditingController(
    text: widget.source.kind == KitModDataSourceKind.http
        ? widget.source.url
        : widget.source.command,
  );

  @override
  void dispose() {
    _cmdCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final isHttp = widget.source.kind == KitModDataSourceKind.http;
    final isListen = !isHttp && widget.source.mode == 'listen';
    return KitSettingsRow(
      label: '${widget.source.id} (${isHttp ? "HTTP" : (isListen ? "Listen" : "Poll")})',
      note: isListen
          ? (zh ? '实时流监听 stdout: {{source.text}}' : 'Streaming stdout: {{source.text}}')
          : (zh
                ? '每 ${widget.source.intervalSeconds} 秒刷新: {{source.text}}'
                : 'Every ${widget.source.intervalSeconds}s: {{source.text}}'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (!isHttp) ...<Widget>[
            KitSettingsChip(
              label: isListen ? (zh ? '常驻流' : 'Listen') : (zh ? '定时轮询' : 'Poll'),
              selected: isListen,
              onTap: () => widget.onChanged(
                widget.source.copyWith(
                  mode: isListen ? 'poll' : 'listen',
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
          SizedBox(
            width: 170,
            child: KitSettingsTextField(
              controller: _cmdCtrl,
              autofocus: false,
              maxLength: 200,
              hint: isHttp ? 'https://...' : 'uptime -p',
              onSubmitted: () => widget.onChanged(
                isHttp
                    ? widget.source.copyWith(url: _cmdCtrl.text.trim())
                    : widget.source.copyWith(command: _cmdCtrl.text.trim()),
              ),
            ),
          ),
          const SizedBox(width: 6),
          KitSettingsButton(
            label: zh ? '删除' : 'Del',
            onTap: widget.onRemove,
          ),
        ],
      ),
    );
  }
}

class _MultilineJsonBox extends StatelessWidget {
  const _MultilineJsonBox({
    required this.controller,
    required this.hint,
    this.maxLines = 8,
  });

  final TextEditingController controller;
  final String hint;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: ink.withValues(
          alpha: theme.brightness == Brightness.dark ? 0.08 : 0.05,
        ),
        borderRadius: BorderRadius.circular(style.corner(10)),
        border: Border.all(color: ink.withValues(alpha: 0.14)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: TextField(
          controller: controller,
          maxLines: maxLines,
          minLines: 5,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 11.5,
            color: ink,
            height: 1.35,
          ),
          cursorColor: style.accent(theme),
          decoration: InputDecoration(
            isCollapsed: true,
            border: InputBorder.none,
            hintText: hint,
            hintStyle: TextStyle(
              color: ink.withValues(alpha: 0.4),
              fontSize: 11.5,
            ),
          ),
        ),
      ),
    );
  }
}

class _AtomTextOptionRow extends StatefulWidget {
  const _AtomTextOptionRow({
    required this.label,
    required this.value,
    required this.hint,
    required this.applyLabel,
    required this.onSubmitted,
    super.key,
  });

  final String label;
  final String value;
  final String hint;
  final String applyLabel;
  final ValueChanged<String> onSubmitted;

  @override
  State<_AtomTextOptionRow> createState() => _AtomTextOptionRowState();
}

class _AtomTextOptionRowState extends State<_AtomTextOptionRow> {
  late final TextEditingController _ctrl = TextEditingController(
    text: widget.value,
  );

  @override
  void didUpdateWidget(covariant _AtomTextOptionRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && _ctrl.text != widget.value) {
      _ctrl.text = widget.value;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return KitSettingsRow(
      label: widget.label,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(
            width: 190,
            child: KitSettingsTextField(
              controller: _ctrl,
              autofocus: false,
              maxLength: 120,
              hint: widget.hint,
              onSubmitted: () => widget.onSubmitted(_ctrl.text),
            ),
          ),
          const SizedBox(width: 6),
          KitSettingsButton(
            label: widget.applyLabel,
            onTap: () => widget.onSubmitted(_ctrl.text),
          ),
        ],
      ),
    );
  }
}
