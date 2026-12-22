/// Persisted user preferences and per-monitor/per-resolution grid slot maps for
/// multi-preset Desktop File Icons.
library;

import 'package:denial_design/kit_store.dart';
import 'package:denial_design/kit_style.dart' show kitStyle;
import 'package:denial_module_engine/desktop_icons_spec.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show shellManifestRegistry;
import 'package:flutter/foundation.dart' show ValueNotifier;

const String _kEnabledKey = 'desktopIconsEnabled';
const String _kFlowKey = 'desktopIconsFlow';
const String _kSizeKey = 'desktopIconsSize';
const String _kSortByKey = 'desktopIconsSortBy';
const String _kSortAscKey = 'desktopIconsSortAsc';
const String _kAutoArrangeKey = 'desktopIconsAutoArrange';
const String _kSnapToGridKey = 'desktopIconsSnapToGrid';
const String _kUseStacksKey = 'desktopIconsUseStacks';
const String _kShowHomeKey = 'desktopIconsShowHome';
const String _kShowTrashKey = 'desktopIconsShowTrash';
const String _kShowVolumesKey = 'desktopIconsShowVolumes';
const String _kShowHiddenKey = 'desktopIconsShowHidden';
const String _kPrimaryOnlyKey = 'desktopIconsPrimaryOutputOnly';
const String _kPositionsKey = 'desktopIconsPositions';
const String _kFreePositionsKey = 'desktopIconsFreePositions';
const String _kDisabledMenuItemsKey = 'desktopIconsDisabledMenuItems';
const String _kStackGroupByKey = 'desktopIconsStackGroupBy';
const String _kCustomIconSizeKey = 'desktopIconsCustomIconSize';
const String _kCustomGridGapKey = 'desktopIconsCustomGridGap';
const String _kCustomFontSizeKey = 'desktopIconsCustomFontSize';
const String _kLabelPositionKey = 'desktopIconsLabelPosition';
const String _kShowItemInfoKey = 'desktopIconsShowItemInfo';
const String _kSpringLoadFoldersKey = 'desktopIconsSpringLoadFolders';
const String _kSpringLoadDelayMsKey = 'desktopIconsSpringLoadDelayMs';

/// Customizable optional entries in the desktop right-click context menu.
/// Core actions (`Open`, `Move to Trash`, `Rename`, `Copy`) always remain
/// available so the menu can never become unusable.
enum DesktopMenuOption {
  openWith('openWith', '打开方式', 'Open With', inMacMinimal: true),
  compress('compress', '压缩 / 解压', 'Compress / Extract', inMacMinimal: true),
  duplicate('duplicate', '制作副本', 'Duplicate', inMacMinimal: true),
  alias('alias', '制作替身 (软链接)', 'Make Alias (Symlink)', inMacMinimal: true),
  quickLook('quickLook', '快速查看', 'Quick Look', inMacMinimal: true),
  cut('cut', '剪切', 'Cut', inMacMinimal: false),
  copyPath('copyPath', '复制路径 (独立条目)', 'Copy Path (Standalone Row)', inMacMinimal: false),
  openInTerminal('openInTerminal', '在终端中打开', 'Open in Terminal', inMacMinimal: false),
  showInFiles('showInFiles', '在文件管理器中显示', 'Show in File Manager', inMacMinimal: false),
  share('share', '共享', 'Share', inMacMinimal: true),
  tags('tags', '颜色标签 (7 色点)', 'Color Tags (7 Swatches)', inMacMinimal: true),
  newFiles('newFiles', '空白菜单: 新建文档 (.txt / .md)', 'Blank Menu: New Document (.txt / .md)', inMacMinimal: false);

  const DesktopMenuOption(
    this.id,
    this.labelZh,
    this.labelEn, {
    required this.inMacMinimal,
  });

  final String id;
  final String labelZh;
  final String labelEn;
  final bool inMacMinimal;

  String label({required bool zh}) => zh ? labelZh : labelEn;
}

/// Quick presets for desktop context-menu item visibility.
enum DesktopMenuProfile { full, macMinimal, custom }

Set<String> _parseStringSet(Object? raw) {
  if (raw is! List) return const <String>{};
  final validIds = <String>{for (final o in DesktopMenuOption.values) o.id};
  return <String>{
    for (final entry in raw)
      if (entry is String && validIds.contains(entry)) entry,
  };
}

/// Monotonic revision counter bumped whenever any desktop icons preference or
/// saved slot position changes.
final ValueNotifier<int> kitDesktopIconsRevision = ValueNotifier<int>(0);

/// Lightweight command signal allowing IPC / global shortcuts to drive
/// desktop-icon UI overlays (`menu`, `quicklook`, `rename`, `newfolder`, `close`).
final ValueNotifier<({String op, String arg, int seq})?>
kitDesktopIconsCommand =
    ValueNotifier<({String op, String arg, int seq})?>(null);

int _desktopIconsCmdSeq = 0;

void dispatchDesktopIconsCommand(String op, [String arg = '']) {
  kitDesktopIconsCommand.value = (
    op: op.trim().toLowerCase(),
    arg: arg.trim(),
    seq: ++_desktopIconsCmdSeq,
  );
}

void _bumpRevision() => kitDesktopIconsRevision.value++;

bool? _readNullableBool(Map<String, Object?> data, String key) {
  final raw = data[key];
  return raw is bool ? raw : null;
}

bool _readBool(Map<String, Object?> data, String key, bool fallback) {
  final raw = data[key];
  return raw is bool ? raw : fallback;
}

DesktopIconsFlow? _parseFlow(Object? raw) {
  return switch (raw?.toString()) {
    'topRightVertical' => DesktopIconsFlow.topRightVertical,
    'topLeftVertical' => DesktopIconsFlow.topLeftVertical,
    _ => null,
  };
}

DesktopIconsSizePreset? _parseSize(Object? raw) {
  if (raw is! String || raw.isEmpty) return null;
  for (final v in DesktopIconsSizePreset.values) {
    if (v.id == raw) return v;
  }
  return null;
}

Map<String, Map<String, DesktopGridCoord>> _parsePositions(Object? raw) {
  final out = <String, Map<String, DesktopGridCoord>>{};
  if (raw is! Map) return out;
  for (final outer in raw.entries) {
    final layoutKey = outer.key.toString().trim();
    if (layoutKey.isEmpty || outer.value is! Map) continue;
    final innerMap = <String, DesktopGridCoord>{};
    for (final entry in (outer.value as Map).entries) {
      final id = entry.key.toString();
      final val = entry.value;
      if (id.isEmpty) continue;
      if (val is List && val.length >= 2) {
        final col = val[0] is num ? (val[0] as num).toInt() : null;
        final row = val[1] is num ? (val[1] as num).toInt() : null;
        if (col != null && row != null && col >= 0 && row >= 0) {
          innerMap[id] = DesktopGridCoord(col, row);
        }
      } else if (val is Map) {
        final col = val['c'] is num ? (val['c'] as num).toInt() : null;
        final row = val['r'] is num ? (val['r'] as num).toInt() : null;
        if (col != null && row != null && col >= 0 && row >= 0) {
          innerMap[id] = DesktopGridCoord(col, row);
        }
      }
    }
    if (innerMap.isNotEmpty) out[layoutKey] = innerMap;
  }
  return out;
}

Map<String, Object?> _encodePositions(
  Map<String, Map<String, DesktopGridCoord>> positions,
) {
  final out = <String, Object?>{};
  for (final outer in positions.entries) {
    if (outer.value.isEmpty) continue;
    final inner = <String, Object?>{};
    for (final e in outer.value.entries) {
      inner[e.key] = <int>[e.value.col, e.value.row];
    }
    out[outer.key] = inner;
  }
  return out;
}

Map<String, Map<String, DesktopFreePos>> _parseFreePositions(Object? raw) {
  final out = <String, Map<String, DesktopFreePos>>{};
  if (raw is! Map) return out;
  for (final outer in raw.entries) {
    final layoutKey = outer.key.toString().trim();
    if (layoutKey.isEmpty || outer.value is! Map) continue;
    final innerMap = <String, DesktopFreePos>{};
    for (final entry in (outer.value as Map).entries) {
      final id = entry.key.toString();
      final val = entry.value;
      if (id.isEmpty) continue;
      if (val is List && val.length >= 2) {
        final dx = val[0] is num ? (val[0] as num).toDouble() : null;
        final dy = val[1] is num ? (val[1] as num).toDouble() : null;
        if (dx != null && dy != null && dx.isFinite && dy.isFinite) {
          innerMap[id] = DesktopFreePos(dx, dy);
        }
      }
    }
    if (innerMap.isNotEmpty) out[layoutKey] = innerMap;
  }
  return out;
}

Map<String, Object?> _encodeFreePositions(
  Map<String, Map<String, DesktopFreePos>> positions,
) {
  final out = <String, Object?>{};
  for (final outer in positions.entries) {
    if (outer.value.isEmpty) continue;
    final inner = <String, Object?>{};
    for (final e in outer.value.entries) {
      inner[e.key] = <double>[
        (e.value.dx * 10).round() / 10.0,
        (e.value.dy * 10).round() / 10.0,
      ];
    }
    out[outer.key] = inner;
  }
  return out;
}

final Map<String, Object?> _initialStore = kitStore.read();

/// User override for enabling desktop icons (`null` = follow active preset).
final ValueNotifier<bool?> kitDesktopIconsEnabled = ValueNotifier<bool?>(
  _readNullableBool(_initialStore, _kEnabledKey),
);

/// User override for flow direction (`null` = follow active preset).
final ValueNotifier<DesktopIconsFlow?> kitDesktopIconsFlow =
    ValueNotifier<DesktopIconsFlow?>(_parseFlow(_initialStore[_kFlowKey]));

/// User override for icon size tier (`null` = follow active preset).
final ValueNotifier<DesktopIconsSizePreset?> kitDesktopIconsSize =
    ValueNotifier<DesktopIconsSizePreset?>(_parseSize(_initialStore[_kSizeKey]));

/// Active sort field for desktop items.
final ValueNotifier<DesktopIconsSortBy> kitDesktopIconsSortBy =
    ValueNotifier<DesktopIconsSortBy>(
      DesktopIconsSortBy.fromId(_initialStore[_kSortByKey]?.toString()),
    );

/// Active sort direction (`true` = ascending).
final ValueNotifier<bool> kitDesktopIconsSortAsc = ValueNotifier<bool>(
  _readBool(_initialStore, _kSortAscKey, true),
);

/// User override for auto-arrange (`null` = follow active preset).
final ValueNotifier<bool?> kitDesktopIconsAutoArrange = ValueNotifier<bool?>(
  _readNullableBool(_initialStore, _kAutoArrangeKey),
);

/// User override for snap-to-grid (`null` = follow active preset; `false` =
/// macOS-style freeform pixel placement anywhere inside workArea).
final ValueNotifier<bool?> kitDesktopIconsSnapToGrid = ValueNotifier<bool?>(
  _readNullableBool(_initialStore, _kSnapToGridKey),
);

/// User override for macOS-style kind Stacks (`null` = follow active preset).
final ValueNotifier<bool?> kitDesktopIconsUseStacks = ValueNotifier<bool?>(
  _readNullableBool(_initialStore, _kUseStacksKey),
);

/// Virtual Home folder icon override (`null` = follow active preset).
final ValueNotifier<bool?> kitDesktopIconsShowHome = ValueNotifier<bool?>(
  _readNullableBool(_initialStore, _kShowHomeKey),
);

/// Virtual Trash / Recycle Bin icon override (`null` = follow active preset).
final ValueNotifier<bool?> kitDesktopIconsShowTrash = ValueNotifier<bool?>(
  _readNullableBool(_initialStore, _kShowTrashKey),
);

/// Virtual removable volumes override (`null` = follow active preset).
final ValueNotifier<bool?> kitDesktopIconsShowVolumes = ValueNotifier<bool?>(
  _readNullableBool(_initialStore, _kShowVolumesKey),
);

/// Show dotfiles / backup files (`false` by default).
final ValueNotifier<bool> kitDesktopIconsShowHidden = ValueNotifier<bool>(
  _readBool(_initialStore, _kShowHiddenKey, false),
);

/// Restrict desktop icons to the primary display by default (`true`).
final ValueNotifier<bool> kitDesktopIconsPrimaryOutputOnly =
    ValueNotifier<bool>(_readBool(_initialStore, _kPrimaryOnlyKey, true));

/// Persisted icon grid coordinates keyed by `"$outputName@${W}x${H}"`.
final ValueNotifier<Map<String, Map<String, DesktopGridCoord>>>
kitDesktopIconsPositions =
    ValueNotifier<Map<String, Map<String, DesktopGridCoord>>>(
      _parsePositions(_initialStore[_kPositionsKey]),
    );

/// Persisted freeform workArea-relative pixel coordinates keyed by
/// `"$outputName@${W}x${H}"`.
final ValueNotifier<Map<String, Map<String, DesktopFreePos>>>
kitDesktopIconsFreePositions =
    ValueNotifier<Map<String, Map<String, DesktopFreePos>>>(
      _parseFreePositions(_initialStore[_kFreePositionsKey]),
    );

/// Set of [DesktopMenuOption.id] values hidden from the desktop context menu.
final ValueNotifier<Set<String>> kitDesktopIconsDisabledMenuItems =
    ValueNotifier<Set<String>>(
      _parseStringSet(_initialStore[_kDisabledMenuItemsKey]),
    );

/// Grouping criterion when Desktop Stacks are enabled (`kind`, `modified`, `tag`).
final ValueNotifier<DesktopStackGroupBy> kitDesktopIconsStackGroupBy =
    ValueNotifier<DesktopStackGroupBy>(
      DesktopStackGroupBy.fromId(_initialStore[_kStackGroupByKey]?.toString()),
    );

/// Optional continuous icon size override (`32..96` pt; `null` uses size preset).
final ValueNotifier<double?> kitDesktopIconsCustomSize =
    ValueNotifier<double?>(_readNullableDouble(_initialStore, _kCustomIconSizeKey));

/// Optional continuous grid spacing override (`4..36` pt; `null` uses preset).
final ValueNotifier<double?> kitDesktopIconsCustomGridGap =
    ValueNotifier<double?>(_readNullableDouble(_initialStore, _kCustomGridGapKey));

/// Optional independent label font-size override (`10..16` pt; `null` follows icon size).
final ValueNotifier<double?> kitDesktopIconsCustomFontSize =
    ValueNotifier<double?>(_readNullableDouble(_initialStore, _kCustomFontSizeKey));

/// Label placement relative to the icon glyph (`bottom` or `right`).
final ValueNotifier<DesktopLabelPosition> kitDesktopIconsLabelPosition =
    ValueNotifier<DesktopLabelPosition>(
      DesktopLabelPosition.fromId(_initialStore[_kLabelPositionKey]?.toString()),
    );

/// Shows a compact subtitle line under each icon label (e.g. file size / item count).
final ValueNotifier<bool> kitDesktopIconsShowItemInfo = ValueNotifier<bool>(
  _readBool(_initialStore, _kShowItemInfoKey, false),
);

/// Opt-in macOS-style spring-loaded desktop folders: hovering a dragged item
/// over a desktop folder blinks and opens it in the file manager (`false` by
/// default so normal drops into folders stay calm and predictable).
final ValueNotifier<bool> kitDesktopIconsSpringLoadFolders =
    ValueNotifier<bool>(
      _readBool(_initialStore, _kSpringLoadFoldersKey, false),
    );

/// Hover delay in milliseconds before a spring-loaded desktop folder opens
/// (`500..2000` ms, default `1000` ms).
final ValueNotifier<int> kitDesktopIconsSpringLoadDelayMs = ValueNotifier<int>(
  _readInt(
    _initialStore,
    _kSpringLoadDelayMsKey,
    DesktopSpringLoadSchedule.defaultDelayMs,
    min: DesktopSpringLoadSchedule.minDelayMs,
    max: DesktopSpringLoadSchedule.maxDelayMs,
  ),
);

int _readInt(
  Map<String, Object?> data,
  String key,
  int fallback, {
  required int min,
  required int max,
}) {
  final raw = data[key];
  if (raw is num && raw.isFinite) {
    return raw.round().clamp(min, max);
  }
  return fallback.clamp(min, max);
}

double? _readNullableDouble(Map<String, Object?> data, String key) {
  final raw = data[key];
  return raw is num && raw.isFinite ? raw.toDouble() : null;
}

DesktopIconDimensions effectiveDesktopIconDimensions(String presetId) =>
    DesktopIconDimensions.fromPreset(
      effectiveDesktopIconsSize(presetId),
      customIconSize: kitDesktopIconsCustomSize.value,
      customFontSize: kitDesktopIconsCustomFontSize.value,
      labelPosition: kitDesktopIconsLabelPosition.value,
      showItemInfo: kitDesktopIconsShowItemInfo.value,
    );

/// Resolves the effective [DesktopIconsPresetPolicy], preferring:
/// 1. the active [ShellManifest]'s plugin-owned `desktopIconsPolicy`,
/// 2. the active look's `chrome.desktopIconsPolicy`,
/// 3. the legacy built-in [desktopIconsPolicyForPreset] fallback.
DesktopIconsPresetPolicy effectiveDesktopIconsPolicy(String presetId) {
  final manifestPolicy =
      shellManifestRegistry.resolveActive(presetId)?.desktopIconsPolicy;
  if (manifestPolicy != null) return manifestPolicy;
  final lookPolicy = kitStyle.value.chrome.desktopIconsPolicy.trim();
  if (kitStyle.hasManifestOverride ||
      (lookPolicy.isNotEmpty && lookPolicy != 'mac')) {
    return desktopIconsPolicyForPreset(lookPolicy);
  }
  return desktopIconsPolicyForPreset(presetId);
}

/// Resolves preset-appropriate outer corner radius for desktop modal dialogs
/// (Get Info, Open With, Tags, Delete Immediately) from the active look's
/// `chrome.desktopIconCornerRadius` when declared.
double desktopDialogRadiusForPreset(String presetId, {double base = 18}) {
  final chromeRadius = kitStyle.value.chrome.desktopIconCornerRadius;
  if (chromeRadius != null) {
    return chromeRadius > base ? base : chromeRadius;
  }
  return base;
}

({double gapX, double gapY}) effectiveDesktopGridGap(String presetId) {
  final custom = kitDesktopIconsCustomGridGap.value;
  if (custom != null) {
    final g = custom.clamp(4.0, 36.0).toDouble();
    return (gapX: g, gapY: g);
  }
  final policy = effectiveDesktopIconsPolicy(presetId);
  return (gapX: policy.gridGapX, gapY: policy.gridGapY);
}

void setKitDesktopIconsStackGroupBy(DesktopStackGroupBy value) {
  if (kitDesktopIconsStackGroupBy.value == value) return;
  kitDesktopIconsStackGroupBy.value = value;
  kitStore.put(_kStackGroupByKey, value.id);
  _bumpRevision();
}

void setKitDesktopIconsCustomSize(double? value) {
  final clamped = value?.clamp(32.0, 96.0).toDouble();
  if (kitDesktopIconsCustomSize.value == clamped) return;
  kitDesktopIconsCustomSize.value = clamped;
  kitStore.put(_kCustomIconSizeKey, clamped);
  _bumpRevision();
}

void setKitDesktopIconsCustomGridGap(double? value) {
  final clamped = value?.clamp(4.0, 36.0).toDouble();
  if (kitDesktopIconsCustomGridGap.value == clamped) return;
  kitDesktopIconsCustomGridGap.value = clamped;
  kitStore.put(_kCustomGridGapKey, clamped);
  _bumpRevision();
}

void setKitDesktopIconsCustomFontSize(double? value) {
  final clamped = value?.clamp(10.0, 16.0).toDouble();
  if (kitDesktopIconsCustomFontSize.value == clamped) return;
  kitDesktopIconsCustomFontSize.value = clamped;
  kitStore.put(_kCustomFontSizeKey, clamped);
  _bumpRevision();
}

void setKitDesktopIconsLabelPosition(DesktopLabelPosition value) {
  if (kitDesktopIconsLabelPosition.value == value) return;
  kitDesktopIconsLabelPosition.value = value;
  kitStore.put(_kLabelPositionKey, value.id);
  _bumpRevision();
}

void setKitDesktopIconsShowItemInfo(bool value) {
  if (kitDesktopIconsShowItemInfo.value == value) return;
  kitDesktopIconsShowItemInfo.value = value;
  kitStore.put(_kShowItemInfoKey, value);
  _bumpRevision();
}

/// Returns whether optional context-menu entry [option] is currently enabled.
bool isDesktopMenuItemEnabled(DesktopMenuOption option) =>
    !kitDesktopIconsDisabledMenuItems.value.contains(option.id);

/// Enables or hides one optional desktop context-menu entry.
void setDesktopMenuItemEnabled(DesktopMenuOption option, bool enabled) {
  final cur = kitDesktopIconsDisabledMenuItems.value;
  final isDisabled = cur.contains(option.id);
  if (enabled == !isDisabled) return;
  final next = Set<String>.of(cur);
  if (enabled) {
    next.remove(option.id);
  } else {
    next.add(option.id);
  }
  kitDesktopIconsDisabledMenuItems.value = Set<String>.unmodifiable(next);
  kitStore.put(
    _kDisabledMenuItemsKey,
    next.isEmpty ? null : (next.toList()..sort()),
  );
  _bumpRevision();
}

/// Applies either the rich default menu ([DesktopMenuProfile.full]) or the
/// restrained macOS Finder menu ([DesktopMenuProfile.macMinimal]).
void applyDesktopMenuProfile(DesktopMenuProfile profile) {
  if (profile == DesktopMenuProfile.custom) return;
  final next = profile == DesktopMenuProfile.full
      ? const <String>{}
      : <String>{
          for (final o in DesktopMenuOption.values)
            if (!o.inMacMinimal) o.id,
        };
  kitDesktopIconsDisabledMenuItems.value = Set<String>.unmodifiable(next);
  kitStore.put(
    _kDisabledMenuItemsKey,
    next.isEmpty ? null : (next.toList()..sort()),
  );
  _bumpRevision();
}

/// Classifies the current menu toggles into [DesktopMenuProfile].
DesktopMenuProfile currentDesktopMenuProfile() {
  final disabled = kitDesktopIconsDisabledMenuItems.value;
  if (disabled.isEmpty) return DesktopMenuProfile.full;
  final minimalDisabled = <String>{
    for (final o in DesktopMenuOption.values)
      if (!o.inMacMinimal) o.id,
  };
  if (disabled.length == minimalDisabled.length &&
      disabled.containsAll(minimalDisabled)) {
    return DesktopMenuProfile.macMinimal;
  }
  return DesktopMenuProfile.custom;
}

// ── Effective Preset-Aware Resolvers ──────────────────────────────────────────

bool effectiveDesktopIconsEnabled(String presetId) =>
    kitDesktopIconsEnabled.value ??
    effectiveDesktopIconsPolicy(presetId).defaultEnabled;

DesktopIconsFlow effectiveDesktopIconsFlow(String presetId) =>
    kitDesktopIconsFlow.value ??
    effectiveDesktopIconsPolicy(presetId).defaultFlow;

DesktopIconsSizePreset effectiveDesktopIconsSize(String presetId) =>
    kitDesktopIconsSize.value ??
    effectiveDesktopIconsPolicy(presetId).defaultSize;

bool effectiveDesktopIconsAutoArrange(String presetId) =>
    kitDesktopIconsAutoArrange.value ??
    effectiveDesktopIconsPolicy(presetId).defaultAutoArrange;

bool effectiveDesktopIconsSnapToGrid(String presetId) =>
    kitDesktopIconsSnapToGrid.value ??
    effectiveDesktopIconsPolicy(presetId).defaultSnapToGrid;

bool effectiveDesktopIconsUseStacks(String presetId) =>
    kitDesktopIconsUseStacks.value ??
    effectiveDesktopIconsPolicy(presetId).defaultUseStacks;

bool effectiveDesktopIconsShowHome(String presetId) =>
    kitDesktopIconsShowHome.value ??
    effectiveDesktopIconsPolicy(presetId).defaultShowHome;

bool effectiveDesktopIconsShowTrash(String presetId) =>
    kitDesktopIconsShowTrash.value ??
    effectiveDesktopIconsPolicy(presetId).defaultShowTrash;

bool effectiveDesktopIconsShowVolumes(String presetId) =>
    kitDesktopIconsShowVolumes.value ??
    effectiveDesktopIconsPolicy(presetId).defaultShowVolumes;

// ── Mutators ──────────────────────────────────────────────────────────────────

void setKitDesktopIconsEnabled(bool? value) {
  if (kitDesktopIconsEnabled.value == value) return;
  kitDesktopIconsEnabled.value = value;
  kitStore.put(_kEnabledKey, value);
  _bumpRevision();
}

void setKitDesktopIconsFlow(DesktopIconsFlow? value) {
  if (kitDesktopIconsFlow.value == value) return;
  kitDesktopIconsFlow.value = value;
  kitStore.put(_kFlowKey, value?.name);
  _bumpRevision();
}

void setKitDesktopIconsSize(DesktopIconsSizePreset? value) {
  final changedCustom = kitDesktopIconsCustomSize.value != null;
  if (kitDesktopIconsSize.value == value && !changedCustom) return;
  kitDesktopIconsSize.value = value;
  kitDesktopIconsCustomSize.value = null;
  kitStore.put(_kSizeKey, value?.id);
  kitStore.put(_kCustomIconSizeKey, null);
  _bumpRevision();
}

void setKitDesktopIconsSort(DesktopIconsSortBy by, {bool? ascending}) {
  final nextAsc = ascending ?? kitDesktopIconsSortAsc.value;
  if (kitDesktopIconsSortBy.value == by &&
      kitDesktopIconsSortAsc.value == nextAsc) {
    return;
  }
  kitDesktopIconsSortBy.value = by;
  kitDesktopIconsSortAsc.value = nextAsc;
  kitStore.put(_kSortByKey, by.id);
  kitStore.put(_kSortAscKey, nextAsc);
  _bumpRevision();
}

void setKitDesktopIconsAutoArrange(bool? value) {
  if (kitDesktopIconsAutoArrange.value == value) return;
  kitDesktopIconsAutoArrange.value = value;
  kitStore.put(_kAutoArrangeKey, value);
  _bumpRevision();
}

void setKitDesktopIconsSnapToGrid(bool? value) {
  if (kitDesktopIconsSnapToGrid.value == value) return;
  kitDesktopIconsSnapToGrid.value = value;
  kitStore.put(_kSnapToGridKey, value);
  _bumpRevision();
}

void setKitDesktopIconsUseStacks(bool? value) {
  if (kitDesktopIconsUseStacks.value == value) return;
  kitDesktopIconsUseStacks.value = value;
  kitStore.put(_kUseStacksKey, value);
  _bumpRevision();
}

void setKitDesktopIconsShowHome(bool? value) {
  if (kitDesktopIconsShowHome.value == value) return;
  kitDesktopIconsShowHome.value = value;
  kitStore.put(_kShowHomeKey, value);
  _bumpRevision();
}

void setKitDesktopIconsShowTrash(bool? value) {
  if (kitDesktopIconsShowTrash.value == value) return;
  kitDesktopIconsShowTrash.value = value;
  kitStore.put(_kShowTrashKey, value);
  _bumpRevision();
}

void setKitDesktopIconsShowVolumes(bool? value) {
  if (kitDesktopIconsShowVolumes.value == value) return;
  kitDesktopIconsShowVolumes.value = value;
  kitStore.put(_kShowVolumesKey, value);
  _bumpRevision();
}

void setKitDesktopIconsShowHidden(bool value) {
  if (kitDesktopIconsShowHidden.value == value) return;
  kitDesktopIconsShowHidden.value = value;
  kitStore.put(_kShowHiddenKey, value);
  _bumpRevision();
}

void setKitDesktopIconsPrimaryOutputOnly(bool value) {
  if (kitDesktopIconsPrimaryOutputOnly.value == value) return;
  kitDesktopIconsPrimaryOutputOnly.value = value;
  kitStore.put(_kPrimaryOnlyKey, value);
  _bumpRevision();
}

void setKitDesktopIconsSpringLoadFolders(bool value) {
  if (kitDesktopIconsSpringLoadFolders.value == value) return;
  kitDesktopIconsSpringLoadFolders.value = value;
  kitStore.put(_kSpringLoadFoldersKey, value);
  _bumpRevision();
}

void setKitDesktopIconsSpringLoadDelayMs(int ms) {
  final clamped = DesktopSpringLoadSchedule.clampDelayMs(ms);
  if (kitDesktopIconsSpringLoadDelayMs.value == clamped) return;
  kitDesktopIconsSpringLoadDelayMs.value = clamped;
  kitStore.put(_kSpringLoadDelayMsKey, clamped);
  _bumpRevision();
}

/// Resets all user overrides back to active preset defaults while keeping saved
/// custom positions intact unless [clearPositions] is true.
void resetKitDesktopIconsToPresetDefaults({bool clearPositions = false}) {
  setKitDesktopIconsEnabled(null);
  setKitDesktopIconsFlow(null);
  setKitDesktopIconsSize(null);
  setKitDesktopIconsCustomSize(null);
  setKitDesktopIconsCustomGridGap(null);
  setKitDesktopIconsCustomFontSize(null);
  setKitDesktopIconsLabelPosition(DesktopLabelPosition.bottom);
  setKitDesktopIconsShowItemInfo(false);
  setKitDesktopIconsStackGroupBy(DesktopStackGroupBy.kind);
  setKitDesktopIconsAutoArrange(null);
  setKitDesktopIconsSnapToGrid(null);
  setKitDesktopIconsUseStacks(null);
  setKitDesktopIconsShowHome(null);
  setKitDesktopIconsShowTrash(null);
  setKitDesktopIconsShowVolumes(null);
  setKitDesktopIconsShowHidden(false);
  setKitDesktopIconsPrimaryOutputOnly(true);
  setKitDesktopIconsSpringLoadFolders(false);
  setKitDesktopIconsSpringLoadDelayMs(DesktopSpringLoadSchedule.defaultDelayMs);
  setKitDesktopIconsSort(DesktopIconsSortBy.name, ascending: true);
  applyDesktopMenuProfile(DesktopMenuProfile.full);
  if (clearPositions) {
    kitDesktopIconsPositions.value =
        const <String, Map<String, DesktopGridCoord>>{};
    kitDesktopIconsFreePositions.value =
        const <String, Map<String, DesktopFreePos>>{};
    kitStore.put(_kPositionsKey, null);
    kitStore.put(_kFreePositionsKey, null);
    _bumpRevision();
  }
}

/// Persists updated icon grid coordinates for [layoutKey] (`"$output@${W}x${H}"`),
/// merging into existing entries so temporarily unmounted items keep their slots.
void saveDesktopIconPositionsForLayout(
  String layoutKey,
  Map<String, DesktopGridCoord> updates, {
  bool replace = false,
}) {
  if (layoutKey.trim().isEmpty) return;
  final next = <String, Map<String, DesktopGridCoord>>{
    for (final e in kitDesktopIconsPositions.value.entries)
      e.key: Map<String, DesktopGridCoord>.from(e.value),
  };
  final target = replace
      ? <String, DesktopGridCoord>{}
      : (next[layoutKey] ?? <String, DesktopGridCoord>{});
  target.addAll(updates);
  if (target.isEmpty) {
    next.remove(layoutKey);
  } else {
    next[layoutKey] = target;
  }
  kitDesktopIconsPositions.value = next;
  kitStore.put(_kPositionsKey, _encodePositions(next));
  _bumpRevision();
}

/// Persists arbitrary workArea-relative pixel coordinates for [layoutKey] when
/// operating in macOS-style freeform mode (`snapToGrid == false`).
void saveDesktopIconFreePositionsForLayout(
  String layoutKey,
  Map<String, DesktopFreePos> updates, {
  bool replace = false,
}) {
  if (layoutKey.trim().isEmpty) return;
  final next = <String, Map<String, DesktopFreePos>>{
    for (final e in kitDesktopIconsFreePositions.value.entries)
      e.key: Map<String, DesktopFreePos>.from(e.value),
  };
  final target = replace
      ? <String, DesktopFreePos>{}
      : (next[layoutKey] ?? <String, DesktopFreePos>{});
  target.addAll(updates);
  if (target.isEmpty) {
    next.remove(layoutKey);
  } else {
    next[layoutKey] = target;
  }
  kitDesktopIconsFreePositions.value = next;
  kitStore.put(_kFreePositionsKey, _encodeFreePositions(next));
  _bumpRevision();
}

/// Clears saved manual coordinates (both grid and freeform) for [layoutKey]
/// (used by Clean Up / Sort).
void clearDesktopIconPositionsForLayout(String layoutKey) {
  final hasGrid = kitDesktopIconsPositions.value.containsKey(layoutKey);
  final hasFree = kitDesktopIconsFreePositions.value.containsKey(layoutKey);
  if (!hasGrid && !hasFree) return;
  if (hasGrid) {
    saveDesktopIconPositionsForLayout(
      layoutKey,
      const <String, DesktopGridCoord>{},
      replace: true,
    );
  }
  if (hasFree) {
    saveDesktopIconFreePositionsForLayout(
      layoutKey,
      const <String, DesktopFreePos>{},
      replace: true,
    );
  }
}

/// Migrates a saved icon coordinate key from [oldId] to [newId] across all
/// persisted monitor layouts (grid + freeform) so renaming preserves position.
void migrateDesktopIconPositionId(String oldId, String newId) {
  if (oldId == newId || oldId.isEmpty || newId.isEmpty) return;
  var changed = false;
  final nextGrid = <String, Map<String, DesktopGridCoord>>{};
  for (final outer in kitDesktopIconsPositions.value.entries) {
    final copy = Map<String, DesktopGridCoord>.from(outer.value);
    final coord = copy.remove(oldId);
    if (coord != null) {
      copy[newId] = coord;
      changed = true;
    }
    if (copy.isNotEmpty) nextGrid[outer.key] = copy;
  }
  final nextFree = <String, Map<String, DesktopFreePos>>{};
  for (final outer in kitDesktopIconsFreePositions.value.entries) {
    final copy = Map<String, DesktopFreePos>.from(outer.value);
    final pos = copy.remove(oldId);
    if (pos != null) {
      copy[newId] = pos;
      changed = true;
    }
    if (copy.isNotEmpty) nextFree[outer.key] = copy;
  }
  if (!changed) return;
  kitDesktopIconsPositions.value = nextGrid;
  kitDesktopIconsFreePositions.value = nextFree;
  kitStore.put(_kPositionsKey, _encodePositions(nextGrid));
  kitStore.put(_kFreePositionsKey, _encodeFreePositions(nextFree));
  _bumpRevision();
}

/// Resolves which output owns [itemId] when multi-monitor desktop icons are
/// enabled (`primaryOutputOnly == false`), ensuring an item never renders
/// duplicated across two monitors simultaneously.
String? resolveDesktopItemOwnerOutput(String itemId) {
  for (final entry in kitDesktopIconsFreePositions.value.entries) {
    if (!entry.value.containsKey(itemId)) continue;
    final at = entry.key.indexOf('@');
    if (at > 0) return entry.key.substring(0, at);
  }
  for (final entry in kitDesktopIconsPositions.value.entries) {
    if (!entry.value.containsKey(itemId)) continue;
    final at = entry.key.indexOf('@');
    if (at > 0) return entry.key.substring(0, at);
  }
  return null;
}
