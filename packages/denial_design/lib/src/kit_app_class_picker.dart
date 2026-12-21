import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../kit_l10n.dart';
import '../kit_settings_ui.dart';

/// Candidate application or open window presented as a clickable chip inside
/// [KitAppClassPicker].
class KitAppClassOption {
  const KitAppClassOption({
    required this.appId,
    required this.label,
    this.isOpenWindow = false,
  });

  final String appId;
  final String label;
  final bool isOpenWindow;
}

/// Calico `class_picker`-inspired direct-manipulation app selector.
///
/// Shows currently open windows first as one-click chips, plus a live search
/// box over installed applications, so users never have to memorize or type raw
/// Wayland `appId` strings like `org.mozilla.firefox`.
class KitAppClassPicker extends StatefulWidget {
  const KitAppClassPicker({
    required this.openWindows,
    required this.installedApps,
    required this.selectedAppId,
    required this.onSelected,
    this.searchHint,
    super.key,
  });

  final List<KitAppClassOption> openWindows;
  final List<KitAppClassOption> installedApps;
  final String selectedAppId;
  final ValueChanged<KitAppClassOption> onSelected;
  final String? searchHint;

  @override
  State<KitAppClassPicker> createState() => _KitAppClassPickerState();
}

class _KitAppClassPickerState extends State<KitAppClassPicker> {
  final TextEditingController _queryCtrl = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _queryCtrl.addListener(_onQueryChanged);
  }

  @override
  void dispose() {
    _queryCtrl
      ..removeListener(_onQueryChanged)
      ..dispose();
    super.dispose();
  }

  void _onQueryChanged() {
    final next = _queryCtrl.text.trim();
    if (next != _query) setState(() => _query = next);
  }

  List<KitAppClassOption> _filteredInstalled() {
    final openIds = <String>{
      for (final w in widget.openWindows) w.appId.toLowerCase(),
    };
    final q = _query.toLowerCase();
    final out = <KitAppClassOption>[];
    for (final app in widget.installedApps) {
      if (openIds.contains(app.appId.toLowerCase())) continue;
      if (q.isEmpty ||
          app.label.toLowerCase().contains(q) ||
          app.appId.toLowerCase().contains(q)) {
        out.add(app);
        if (out.length >= 12) break;
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final selectedLower = widget.selectedAppId.trim().toLowerCase();
    final installedMatches = _filteredInstalled();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KitSettingsTextField(
          controller: _queryCtrl,
          hint:
              widget.searchHint ??
              (zh ? '搜索已安装应用，或直接点选下方打开中的窗口' : 'Search apps or pick an open window below'),
          autofocus: false,
          maxLength: 96,
          onSubmitted: () {
            if (installedMatches.isNotEmpty) {
              widget.onSelected(installedMatches.first);
            }
          },
        ),
        if (widget.openWindows.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          Text(
            kitTr(context, 'Open Windows'),
            style: KitSettingsType.caption(context),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final opt in widget.openWindows)
                Semantics(
                  button: true,
                  selected: selectedLower == opt.appId.toLowerCase(),
                  label: opt.label,
                  child: KitSettingsChip(
                    label: opt.label,
                    selected: selectedLower == opt.appId.toLowerCase(),
                    icon: Icons.open_in_new_rounded,
                    onTap: () => widget.onSelected(opt),
                  ),
                ),
            ],
          ),
        ],
        if (installedMatches.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          Text(
            _query.isEmpty
                ? kitTr(context, 'Installed Apps')
                : kitTr(context, 'Matching Apps'),
            style: KitSettingsType.caption(context),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final opt in installedMatches)
                Semantics(
                  button: true,
                  selected: selectedLower == opt.appId.toLowerCase(),
                  label: opt.label,
                  child: KitSettingsChip(
                    label: opt.label,
                    selected: selectedLower == opt.appId.toLowerCase(),
                    icon: Icons.apps_rounded,
                    onTap: () => widget.onSelected(opt),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
