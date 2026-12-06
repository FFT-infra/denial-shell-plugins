/// Pure-data launcher search item and query contract between script packs
/// and Denial's `ShellLauncherSource` integration.
library;

/// Single search result returned by a script pack's `launcherSource` handler.
class ScriptLauncherItem {
  const ScriptLauncherItem({
    required this.packId,
    required this.id,
    required this.name,
    this.subtitle = '',
    this.iconName = 'extension',
    this.actionId = '',
    this.actionParams = const <String, Object?>{},
  });

  final String packId;
  final String id;
  final String name;
  final String subtitle;
  final String iconName;

  /// Optional built-in or script action id triggered when activated.
  final String actionId;

  /// Optional JSON parameters passed with activation / `launcher.onActivate`.
  final Map<String, Object?> actionParams;

  static ScriptLauncherItem? fromJson({
    required String packId,
    required Object? raw,
  }) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString().trim() ?? '';
    final name = raw['name']?.toString().trim() ?? '';
    if (id.isEmpty || name.isEmpty) return null;
    final subtitle = raw['subtitle']?.toString().trim() ?? '';
    final iconName = raw['icon']?.toString().trim() ?? 'extension';
    final actionId = raw['actionId']?.toString().trim() ?? '';
    final rawParams = raw['params'];
    final params = rawParams is Map
        ? rawParams.map<String, Object?>(
            (key, value) => MapEntry(key.toString(), value),
          )
        : const <String, Object?>{};
    return ScriptLauncherItem(
      packId: packId,
      id: id,
      name: name,
      subtitle: subtitle,
      iconName: iconName.isEmpty ? 'extension' : iconName,
      actionId: actionId,
      actionParams: Map<String, Object?>.unmodifiable(params),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'packId': packId,
    'id': id,
    'name': name,
    if (subtitle.isNotEmpty) 'subtitle': subtitle,
    'icon': iconName,
    if (actionId.isNotEmpty) 'actionId': actionId,
    if (actionParams.isNotEmpty) 'params': actionParams,
  };
}
