import 'dart:async';

import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_flutter_sdk/models.dart'
    show
        DenialShortcutBinding,
        DenialShortcutPluginActionTarget,
        PluginActionDescriptor;
import 'package:denial_flutter_sdk/state.dart' show shortcutConfigurationProvider;
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../surface/denial_shortcut_bridge.dart';
import '../surface/denial_shortcut_format.dart';

/// Interactive shortcut recorder and conflict resolver for plugin-registered
/// `ShellAction` entries, backed live by Denial's [shortcutConfigurationProvider].
class ShellPluginShortcutsSection extends ConsumerStatefulWidget {
  const ShellPluginShortcutsSection({
    required this.describeTarget,
    super.key,
  });

  final String Function(DenialShortcutBinding binding, {required bool zh})
  describeTarget;

  @override
  ConsumerState<ShellPluginShortcutsSection> createState() =>
      _ShellPluginShortcutsSectionState();
}

typedef _PendingConflict = ({
  String actionId,
  String? existingActionShortcut,
  String canonical,
  DenialShortcutBinding conflict,
});

class _ShellPluginShortcutsSectionState
    extends ConsumerState<ShellPluginShortcutsSection> {
  final FocusNode _captureFocus = FocusNode(debugLabel: 'plugin-shortcut-rec');

  String? _recordingActionId;
  String? _recordingExistingShortcut;
  String? _busyActionId;
  String? _errorActionId;
  String? _errorMessage;
  _PendingConflict? _pendingConflict;
  bool _showAllActions = false;

  bool _modSuper = false;
  bool _modCtrl = false;
  bool _modAlt = false;
  bool _modShift = false;

  @override
  void dispose() {
    _captureFocus.dispose();
    super.dispose();
  }

  void _startRecording(String actionId, String? existingShortcut) {
    setState(() {
      _recordingActionId = actionId;
      _recordingExistingShortcut = existingShortcut;
      _pendingConflict = null;
      _errorActionId = null;
      _errorMessage = null;
      _syncModifiersFromHardware();
    });
    _captureFocus.requestFocus();
  }

  void _cancelRecording() {
    if (_recordingActionId == null && _pendingConflict == null) return;
    setState(() {
      _recordingActionId = null;
      _recordingExistingShortcut = null;
      _pendingConflict = null;
      _errorActionId = null;
      _errorMessage = null;
      _modSuper = false;
      _modCtrl = false;
      _modAlt = false;
      _modShift = false;
    });
  }

  void _syncModifiersFromHardware() {
    final kb = HardwareKeyboard.instance;
    final pressed = kb.logicalKeysPressed;
    _modSuper = kb.isMetaPressed || pressed.any(_isSuperKey);
    _modCtrl = kb.isControlPressed || pressed.any(_isCtrlKey);
    _modAlt = kb.isAltPressed || pressed.any(_isAltKey);
    _modShift = kb.isShiftPressed || pressed.any(_isShiftKey);
  }

  KeyEventResult _handleCaptureKey(FocusNode node, KeyEvent event) {
    final actionId = _recordingActionId;
    if (actionId == null) return KeyEventResult.ignored;

    final key = event.logicalKey;
    final kb = HardwareKeyboard.instance;
    final pressed = kb.logicalKeysPressed;
    final heldSuper = kb.isMetaPressed || pressed.any(_isSuperKey);
    final heldCtrl = kb.isControlPressed || pressed.any(_isCtrlKey);
    final heldAlt = kb.isAltPressed || pressed.any(_isAltKey);
    final heldShift = kb.isShiftPressed || pressed.any(_isShiftKey);

    if (event is KeyUpEvent) {
      setState(() => _syncModifiersFromHardware());
      return KeyEventResult.handled;
    }

    if (event is! KeyDownEvent) {
      return KeyEventResult.handled;
    }

    if (_isModifierKey(key)) {
      setState(() {
        _modSuper = heldSuper || _isSuperKey(key);
        _modCtrl = heldCtrl || _isCtrlKey(key);
        _modAlt = heldAlt || _isAltKey(key);
        _modShift = heldShift || _isShiftKey(key);
      });
      return KeyEventResult.handled;
    }

    // Bare Escape cancels recording cleanly.
    if (key == LogicalKeyboardKey.escape &&
        !heldSuper &&
        !heldCtrl &&
        !heldAlt &&
        !heldShift) {
      _cancelRecording();
      return KeyEventResult.handled;
    }

    final zh = kitIsChinese(context);
    final token = _logicalKeyToDenialToken(key);
    if (token == null) {
      setState(() {
        _errorActionId = actionId;
        _errorMessage = zh ? '暂不支持该按键，请换一个组合键' : 'Unsupported key; try another combo';
      });
      return KeyEventResult.handled;
    }

    final formatted = formatDenialShortcutFromTokens(
      superKey: heldSuper,
      ctrl: heldCtrl,
      alt: heldAlt,
      shift: heldShift,
      keyToken: token,
    );
    if (formatted == null) {
      setState(() {
        _errorActionId = actionId;
        _errorMessage = zh
            ? '请搭配 Super、Ctrl 或 Alt 修饰键，避免占用普通输入键'
            : 'Combine with Super, Ctrl, or Alt so normal typing is not captured';
      });
      return KeyEventResult.handled;
    }

    final existing = _recordingExistingShortcut;
    setState(() {
      _recordingActionId = null;
      _recordingExistingShortcut = null;
      _busyActionId = actionId;
      _errorActionId = null;
      _errorMessage = null;
      _pendingConflict = null;
      _modSuper = false;
      _modCtrl = false;
      _modAlt = false;
      _modShift = false;
    });
    unawaited(
      _commitBinding(
        actionId: actionId,
        shortcut: formatted,
        existingActionShortcut: existing,
        overwriteConflict: false,
      ),
    );
    return KeyEventResult.handled;
  }

  Future<void> _commitBinding({
    required String actionId,
    required String shortcut,
    required String? existingActionShortcut,
    required bool overwriteConflict,
  }) async {
    final res = await DenialShortcutBridge.bindPluginAction(
      ref,
      actionId: actionId,
      shortcut: shortcut,
      replaceExistingActionShortcut: existingActionShortcut,
      overwriteConflict: overwriteConflict,
    );
    if (!mounted) return;
    if (res.ok) {
      setState(() {
        _busyActionId = null;
        _pendingConflict = null;
        _errorActionId = null;
        _errorMessage = null;
      });
      return;
    }
    if (res.conflict != null) {
      setState(() {
        _busyActionId = null;
        _pendingConflict = (
          actionId: actionId,
          existingActionShortcut: existingActionShortcut,
          canonical: res.canonical ?? shortcut,
          conflict: res.conflict!,
        );
        _errorActionId = null;
        _errorMessage = null;
      });
      return;
    }
    setState(() {
      _busyActionId = null;
      _pendingConflict = null;
      _errorActionId = actionId;
      _errorMessage = res.error ?? (kitIsChinese(context) ? '保存失败' : 'Failed to save');
    });
  }

  Future<void> _unbindAction(String actionId) async {
    setState(() {
      _busyActionId = actionId;
      _pendingConflict = null;
      _errorActionId = null;
      _errorMessage = null;
    });
    final ok = await DenialShortcutBridge.unbindPluginAction(ref, actionId);
    if (!mounted) return;
    setState(() {
      _busyActionId = null;
      if (!ok) {
        _errorActionId = actionId;
        _errorMessage =
            ref.read(shortcutConfigurationProvider).error ??
            (kitIsChinese(context) ? '解除绑定失败' : 'Failed to clear binding');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final p = KitSettingsThemePalette.of(context);
    final shortcutState = ref.watch(shortcutConfigurationProvider);
    final cfg = shortcutState.configuration;
    final bindings = cfg?.shortcuts ?? const <DenialShortcutBinding>[];
    final pluginActions = cfg?.pluginActions ?? const <PluginActionDescriptor>[];

    final bindingByActionId = <String, DenialShortcutBinding>{};
    for (final binding in bindings) {
      final target = binding.target;
      if (target is DenialShortcutPluginActionTarget) {
        bindingByActionId.putIfAbsent(target.id, () => binding);
      }
    }

    final spotBinding = bindingByActionId[DenialShortcutBridge.spotlightActionId];
    final boundOnSuperSpace =
        spotBinding?.shortcut.toLowerCase() == 'super+space';

    final partitioned = partitionFeaturedPluginActions<PluginActionDescriptor>(
      pluginActions,
      idOf: (a) => a.id,
    );
    final visibleActions = _showAllActions
        ? <PluginActionDescriptor>[
            ...partitioned.featured,
            ...partitioned.extra,
          ]
        : partitioned.featured;

    final livePreview = formatLiveModifierPreview(
      superKey: _modSuper,
      ctrl: _modCtrl,
      alt: _modAlt,
      shift: _modShift,
    );

    return Focus(
      focusNode: _captureFocus,
      onKeyEvent: _handleCaptureKey,
      onFocusChange: (hasFocus) {
        if (!hasFocus && _recordingActionId != null) {
          _cancelRecording();
        }
      },
      child: KitSettingsSection(
        title: zh ? '插件动作快捷键' : 'Plugin Action Shortcuts',
        note: zh
            ? '点击右侧按键胶囊即可实时录制并写入 Denial 合成器（支持自动冲突检测）；按 Esc 取消录制。'
            : 'Click any shortcut pill to record a live Denial compositor binding with conflict detection. Press Esc to cancel.',
        children: <Widget>[
          if (!boundOnSuperSpace)
            KitSettingsRow(
              label: zh ? '一键应用 macOS Spotlight 键位' : 'Apply macOS Spotlight Preset',
              note: zh
                  ? '将全域启动器绑定为 Super+Space，并自动把输入法切换移至 Ctrl+Space。'
                  : 'Binds Omni Launcher to Super+Space and moves keyboard layout switching to Ctrl+Space.',
              trailing: KitSettingsButton(
                label: zh ? '绑定 Super+Space' : 'Bind Super+Space',
                icon: Icons.keyboard_rounded,
                primary: true,
                onTap: shortcutState.busy
                    ? null
                    : () => unawaited(
                        DenialShortcutBridge.applyMacOsSpotlightDefaults(ref),
                      ),
              ),
            ),
          if (pluginActions.isEmpty)
            KitSettingsRow(
              label: shortcutState.loading
                  ? (zh ? '正在读取插件动作...' : 'Loading plugin actions...')
                  : (zh ? '暂未发现可绑定的插件动作' : 'No plugin actions reported yet'),
              trailing: KitSettingsButton(
                label: zh ? '刷新' : 'Refresh',
                icon: Icons.refresh_rounded,
                onTap: () => unawaited(
                  ref.read(shortcutConfigurationProvider.notifier).refresh(),
                ),
              ),
            )
          else ...<Widget>[
            for (final action in visibleActions) ...<Widget>[
              _buildActionRow(
                context,
                p: p,
                zh: zh,
                action: action,
                binding: bindingByActionId[action.id],
                isRecording: _recordingActionId == action.id,
                isBusy: _busyActionId == action.id,
                livePreview: livePreview,
              ),
              if (_pendingConflict?.actionId == action.id)
                _buildConflictBanner(
                  context,
                  p: p,
                  zh: zh,
                  conflict: _pendingConflict!,
                ),
              if (_errorActionId == action.id && _errorMessage != null)
                _buildInlineError(
                  context,
                  p: p,
                  message: _errorMessage!,
                ),
            ],
            if (partitioned.extra.isNotEmpty)
              KitSettingsRow(
                label: _showAllActions
                    ? (zh ? '收起其余插件动作' : 'Show fewer plugin actions')
                    : (zh
                          ? '展开其余 ${partitioned.extra.length} 个插件动作'
                          : 'Show ${partitioned.extra.length} more plugin actions'),
                note: zh
                    ? '包含工作区直达、程序坞应用位、托盘收纳等扩展动作。'
                    : 'Includes workspace jumps, dock slot activations, and tray helpers.',
                trailing: KitSettingsButton(
                  label: _showAllActions
                      ? (zh ? '收起' : 'Collapse')
                      : (zh ? '展开' : 'Expand'),
                  icon: _showAllActions
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  onTap: () => setState(() => _showAllActions = !_showAllActions),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildActionRow(
    BuildContext context, {
    required KitSettingsThemePalette p,
    required bool zh,
    required PluginActionDescriptor action,
    required DenialShortcutBinding? binding,
    required bool isRecording,
    required bool isBusy,
    required String livePreview,
  }) {
    final pillLabel = isBusy
        ? (zh ? '保存中...' : 'Saving...')
        : isRecording
        ? (livePreview.isNotEmpty
              ? livePreview
              : (zh ? '请按下快捷键...' : 'Press keys...'))
        : (binding?.shortcut ?? (zh ? '点击绑定' : 'Record'));

    return KitSettingsRow(
      label: action.label,
      note: action.description.isNotEmpty ? action.description : null,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          MouseRegion(
            cursor: isBusy ? MouseCursor.defer : SystemMouseCursors.click,
            child: GestureDetector(
              onTap: isBusy
                  ? null
                  : () {
                      if (isRecording) {
                        _cancelRecording();
                      } else {
                        _startRecording(action.id, binding?.shortcut);
                      }
                    },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: isRecording
                      ? p.accent.withValues(alpha: 0.16)
                      : (binding != null ? p.cardElevatedBg : p.cardBg),
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(
                    color: isRecording
                        ? p.accent
                        : (binding != null
                              ? p.hairline
                              : p.hairline.withValues(alpha: 0.7)),
                    width: isRecording ? 1.2 : 0.75,
                  ),
                ),
                child: Text(
                  pillLabel,
                  style: KitSettingsType.caption(
                    context,
                    color: isRecording
                        ? p.accent
                        : (binding != null ? p.textPrimary : p.textSecondary),
                  ).copyWith(
                    fontWeight: isRecording || binding != null
                        ? FontWeight.w600
                        : FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
          if (binding != null && !isRecording && !isBusy) ...<Widget>[
            const SizedBox(width: 6),
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => unawaited(_unbindAction(action.id)),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    Icons.close_rounded,
                    size: 14,
                    color: p.textSecondary,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildConflictBanner(
    BuildContext context, {
    required KitSettingsThemePalette p,
    required bool zh,
    required _PendingConflict conflict,
  }) {
    final owner = widget.describeTarget(conflict.conflict, zh: zh);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: const Color(0xffff9f0a).withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: const Color(0xffff9f0a).withValues(alpha: 0.36),
            width: 0.8,
          ),
        ),
        child: Row(
          children: <Widget>[
            const Icon(
              Icons.warning_amber_rounded,
              size: 16,
              color: Color(0xffff9f0a),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                zh
                    ? '${conflict.canonical} 当前已被「$owner」占用，是否替换绑定？'
                    : '${conflict.canonical} is already bound to "$owner". Replace it?',
                style: KitSettingsType.caption(context, color: p.textPrimary),
              ),
            ),
            const SizedBox(width: 8),
            KitSettingsButton(
              label: zh ? '取消' : 'Cancel',
              onTap: _cancelRecording,
            ),
            const SizedBox(width: 6),
            KitSettingsButton(
              label: zh ? '替换绑定' : 'Replace',
              primary: true,
              onTap: () {
                setState(() => _busyActionId = conflict.actionId);
                unawaited(
                  _commitBinding(
                    actionId: conflict.actionId,
                    shortcut: conflict.canonical,
                    existingActionShortcut: conflict.existingActionShortcut,
                    overwriteConflict: true,
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInlineError(
    BuildContext context, {
    required KitSettingsThemePalette p,
    required String message,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: Row(
        children: <Widget>[
          const Icon(
            Icons.info_outline_rounded,
            size: 14,
            color: Color(0xffff453a),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              message,
              style: KitSettingsType.caption(
                context,
                color: const Color(0xffff453a),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

bool _isSuperKey(LogicalKeyboardKey key) =>
    key == LogicalKeyboardKey.meta ||
    key == LogicalKeyboardKey.metaLeft ||
    key == LogicalKeyboardKey.metaRight ||
    key == LogicalKeyboardKey.superKey;

bool _isCtrlKey(LogicalKeyboardKey key) =>
    key == LogicalKeyboardKey.control ||
    key == LogicalKeyboardKey.controlLeft ||
    key == LogicalKeyboardKey.controlRight;

bool _isAltKey(LogicalKeyboardKey key) =>
    key == LogicalKeyboardKey.alt ||
    key == LogicalKeyboardKey.altLeft ||
    key == LogicalKeyboardKey.altRight;

bool _isShiftKey(LogicalKeyboardKey key) =>
    key == LogicalKeyboardKey.shift ||
    key == LogicalKeyboardKey.shiftLeft ||
    key == LogicalKeyboardKey.shiftRight;

bool _isModifierKey(LogicalKeyboardKey key) =>
    _isSuperKey(key) ||
    _isCtrlKey(key) ||
    _isAltKey(key) ||
    _isShiftKey(key) ||
    key == LogicalKeyboardKey.capsLock ||
    key == LogicalKeyboardKey.numLock ||
    key == LogicalKeyboardKey.hyper;

String? _logicalKeyToDenialToken(LogicalKeyboardKey key) {
  final special = <LogicalKeyboardKey, String>{
    LogicalKeyboardKey.space: 'Space',
    LogicalKeyboardKey.tab: 'Tab',
    LogicalKeyboardKey.enter: 'Return',
    LogicalKeyboardKey.numpadEnter: 'Return',
    LogicalKeyboardKey.backspace: 'Backspace',
    LogicalKeyboardKey.delete: 'Delete',
    LogicalKeyboardKey.insert: 'Insert',
    LogicalKeyboardKey.home: 'Home',
    LogicalKeyboardKey.end: 'End',
    LogicalKeyboardKey.pageUp: 'PageUp',
    LogicalKeyboardKey.pageDown: 'PageDown',
    LogicalKeyboardKey.arrowUp: 'Up',
    LogicalKeyboardKey.arrowDown: 'Down',
    LogicalKeyboardKey.arrowLeft: 'Left',
    LogicalKeyboardKey.arrowRight: 'Right',
    LogicalKeyboardKey.printScreen: 'Print',
    LogicalKeyboardKey.pause: 'Pause',
    LogicalKeyboardKey.scrollLock: 'ScrollLock',
    LogicalKeyboardKey.escape: 'Escape',
    LogicalKeyboardKey.minus: 'Minus',
    LogicalKeyboardKey.equal: 'Equal',
    LogicalKeyboardKey.bracketLeft: 'BracketLeft',
    LogicalKeyboardKey.bracketRight: 'BracketRight',
    LogicalKeyboardKey.backslash: 'Backslash',
    LogicalKeyboardKey.semicolon: 'Semicolon',
    LogicalKeyboardKey.quoteSingle: 'Apostrophe',
    LogicalKeyboardKey.backquote: 'Grave',
    LogicalKeyboardKey.comma: 'Comma',
    LogicalKeyboardKey.period: 'Period',
    LogicalKeyboardKey.slash: 'Slash',
    LogicalKeyboardKey.f1: 'F1',
    LogicalKeyboardKey.f2: 'F2',
    LogicalKeyboardKey.f3: 'F3',
    LogicalKeyboardKey.f4: 'F4',
    LogicalKeyboardKey.f5: 'F5',
    LogicalKeyboardKey.f6: 'F6',
    LogicalKeyboardKey.f7: 'F7',
    LogicalKeyboardKey.f8: 'F8',
    LogicalKeyboardKey.f9: 'F9',
    LogicalKeyboardKey.f10: 'F10',
    LogicalKeyboardKey.f11: 'F11',
    LogicalKeyboardKey.f12: 'F12',
    LogicalKeyboardKey.audioVolumeUp: 'AudioRaiseVolume',
    LogicalKeyboardKey.audioVolumeDown: 'AudioLowerVolume',
    LogicalKeyboardKey.audioVolumeMute: 'AudioMute',
    LogicalKeyboardKey.mediaPlayPause: 'AudioPlay',
    LogicalKeyboardKey.mediaTrackNext: 'AudioNext',
    LogicalKeyboardKey.mediaTrackPrevious: 'AudioPrev',
    LogicalKeyboardKey.brightnessUp: 'MonBrightnessUp',
    LogicalKeyboardKey.brightnessDown: 'MonBrightnessDown',
  }[key];
  if (special != null) return special;

  final label = key.keyLabel.trim();
  if (label.length == 1) {
    final code = label.codeUnitAt(0);
    if ((code >= 0x41 && code <= 0x5A) ||
        (code >= 0x61 && code <= 0x7A) ||
        (code >= 0x30 && code <= 0x39)) {
      return label.toUpperCase();
    }
  }
  return null;
}
