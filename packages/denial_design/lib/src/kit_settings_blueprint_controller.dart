import 'package:flutter/foundation.dart';

import '../kit_settings_blueprint.dart';

/// Shared runtime controller holding the active [ShellSettingsBlueprint]
/// resolved from the current preset, manifest, or JS pack, alongside user
/// runtime toggles (`showAllUnderlying` and `modifiedOnly`).
class KitSettingsBlueprintController extends ChangeNotifier {
  ShellSettingsBlueprint _blueprint = ShellSettingsBlueprint.empty;
  bool _showAllUnderlying = false;
  bool _modifiedOnly = false;

  ShellSettingsBlueprint get blueprint => _blueprint;
  bool get showAllUnderlying => _showAllUnderlying;
  bool get modifiedOnly => _modifiedOnly;

  bool get hasHiddenItems => _blueprint.hasHiddenItems;

  bool isHubVisible(String hubId) =>
      _blueprint.isHubVisible(hubId, showAllUnderlying: _showAllUnderlying);

  bool isTabVisible(String hubId, String tabId) => _blueprint.isTabVisible(
    hubId,
    tabId,
    showAllUnderlying: _showAllUnderlying,
  );

  bool isSectionVisible(String hubId, String sectionId) =>
      _blueprint.isSectionVisible(
        hubId,
        sectionId,
        showAllUnderlying: _showAllUnderlying,
      );

  bool hasHiddenForHub(String hubId) => _blueprint.hasHiddenForHub(hubId);

  ShellSettingsHubOverride? overrideFor(String hubId) =>
      _blueprint.overrideFor(hubId);

  String? preferredTabFor(String hubId) => _blueprint.preferredTabFor(hubId);

  void setBlueprint(ShellSettingsBlueprint next) {
    _blueprint = next;
    notifyListeners();
  }

  void setShowAllUnderlying(bool next) {
    if (_showAllUnderlying == next) return;
    _showAllUnderlying = next;
    notifyListeners();
  }

  void setModifiedOnly(bool next) {
    if (_modifiedOnly == next) return;
    _modifiedOnly = next;
    notifyListeners();
  }
}

/// Global settings blueprint controller listened to by the Settings window
/// sidebar, sub-tabs, and individual hub sections.
final KitSettingsBlueprintController kitSettingsBlueprint =
    KitSettingsBlueprintController();
