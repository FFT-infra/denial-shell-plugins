/// Zero-Idle USB / removable drive status bar chip and safe-eject popover
/// backed by [shellRemovableStorage] and [ShellDataBus] `storage` topic.
library;

import 'dart:async';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/removable_storage_service.dart';
import 'package:denial_services/shell_data_bus.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_status_cell.dart';

bool _sameDriveList(
  List<RemovableDriveVolume> a,
  List<RemovableDriveVolume> b,
) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    final x = a[i];
    final y = b[i];
    if (x.devicePath != y.devicePath ||
        x.label != y.label ||
        x.sizeBytes != y.sizeBytes ||
        x.mountPoints.length != y.mountPoints.length) {
      return false;
    }
    for (var j = 0; j < x.mountPoints.length; j++) {
      if (x.mountPoints[j] != y.mountPoints[j]) return false;
    }
  }
  return true;
}

class _BarUsbDrivesNotifier extends Notifier<List<RemovableDriveVolume>> {
  @override
  List<RemovableDriveVolume> build() {
    // Keep a single persistent subscription for the provider's lifetime; using
    // ref.invalidateSelf() would bounce topic demand 1 -> 0 -> 1 on every
    // publish and re-trigger immediate storage probes.
    final sub = shellDataBus.subscribe(const <String>['storage'], () {
      final next = shellRemovableStorage.drives;
      if (!_sameDriveList(state, next)) state = next;
    });
    ref.onDispose(sub.cancel);
    return shellRemovableStorage.drives;
  }
}

/// Watches [ShellDataBus] `storage` updates and exposes the current list of
/// removable volumes from [shellRemovableStorage] without bouncing bus demand.
final barUsbDrivesProvider = NotifierProvider.autoDispose<
  _BarUsbDrivesNotifier,
  List<RemovableDriveVolume>
>(_BarUsbDrivesNotifier.new);

/// Compact menu bar status cell shown ONLY when at least one removable USB /
/// block drive is detected.
class BarUsbStatusItem extends StatelessWidget {
  const BarUsbStatusItem({
    required this.drives,
    required this.ink,
    required this.width,
    required this.anchorKey,
    required this.open,
    required this.secondaryOpen,
    required this.onTap,
    required this.onSecondaryTapAt,
    super.key,
  });

  final List<RemovableDriveVolume> drives;
  final Color ink;
  final double width;
  final GlobalKey? anchorKey;
  final bool open;
  final bool secondaryOpen;
  final VoidCallback onTap;
  final ValueChanged<Offset> onSecondaryTapAt;

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final label = drives.length == 1
        ? drives.first.displayName
        : '${drives.length}';
    return KeyedSubtree(
      key: anchorKey,
      child: BarStatusCell(
        ink: ink,
        width: width,
        open: open,
        secondaryOpen: secondaryOpen,
        onTap: onTap,
        onSecondaryTapAt: onSecondaryTapAt,
        tooltip: zh
            ? '可移动存储 (${drives.length}): ${drives.map((d) => d.displayName).join(', ')}'
            : 'Removable storage (${drives.length}): ${drives.map((d) => d.displayName).join(', ')}',
        child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(Icons.usb_rounded, size: 13.5, color: ink),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BarType.caption.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: ink,
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}

/// Popover listing detected removable drives with one-click Safe Eject
/// (`udisksctl unmount` + `udisksctl power-off` via [shellRemovableStorage]).
class UsbEjectPopover extends ConsumerStatefulWidget {
  const UsbEjectPopover({required this.onClose, super.key});

  final VoidCallback onClose;

  @override
  ConsumerState<UsbEjectPopover> createState() => _UsbEjectPopoverState();
}

class _UsbEjectPopoverState extends ConsumerState<UsbEjectPopover> {
  final Set<String> _ejecting = <String>{};
  String? _statusMsg;
  bool _statusOk = true;

  Future<void> _eject(RemovableDriveVolume drive) async {
    if (_ejecting.contains(drive.devicePath)) return;
    setState(() {
      _ejecting.add(drive.devicePath);
      _statusMsg = null;
    });
    final res = await shellRemovableStorage.safeEject(drive);
    if (!mounted) return;
    setState(() {
      _ejecting.remove(drive.devicePath);
      _statusOk = res.ok;
      _statusMsg = res.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final drives = ref.watch(barUsbDrivesProvider);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final dark = theme.brightness == Brightness.dark;
    final zh = kitIsChinese(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.usb_rounded, size: 15, color: accent),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  zh ? '可移动存储设备' : 'Removable Storage',
                  style: KitTypography.title.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ),
              Pressable(
                onTap: () =>
                    unawaited(shellRemovableStorage.refresh(force: true)),
                scale: Pressable.small,
                wash: true,
                shape: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    KitIcons.arrowClockwise,
                    size: 13,
                    color: theme.colors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          if (_statusMsg != null) ...<Widget>[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: (_statusOk ? accent : const Color(0xffff453a))
                    .withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(style.corner(8)),
              ),
              child: Text(
                _statusMsg!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: KitTypography.caption.copyWith(
                  fontSize: 11,
                  color: _statusOk
                      ? theme.colors.textPrimary
                      : const Color(0xffff453a),
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          if (drives.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Center(
                child: Text(
                  zh ? '当前未检测到可移动设备' : 'No removable drives connected',
                  style: KitTypography.caption.copyWith(
                    color: theme.colors.textSecondary,
                  ),
                ),
              ),
            )
          else
            for (var i = 0; i < drives.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(height: 7),
              _buildDriveCard(drives[i], theme, style, accent, dark, zh),
            ],
        ],
      ),
    );
  }

  Widget _buildDriveCard(
    RemovableDriveVolume drive,
    ShellThemeData theme,
    KitStyle style,
    Color accent,
    bool dark,
    bool zh,
  ) {
    final busy = _ejecting.contains(drive.devicePath);
    final metaParts = <String>[
      drive.sizeLabel,
      if (drive.fsType.isNotEmpty) drive.fsType,
      if (drive.isMounted)
        drive.mountPoints.first
      else
        (zh ? '未挂载' : 'Unmounted'),
    ];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colors.textPrimary.withValues(alpha: dark ? 0.06 : 0.045),
        borderRadius: BorderRadius.circular(style.corner(9)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  drive.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KitTypography.menuRow.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: theme.colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  metaParts.join(', '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KitTypography.caption.copyWith(
                    fontSize: 10.8,
                    color: theme.colors.textSecondary,
                  ),
                ),
                Text(
                  drive.devicePath,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KitTypography.caption.copyWith(
                    fontSize: 10,
                    color: theme.colors.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Pressable(
            onTap: busy ? null : () => unawaited(_eject(drive)),
            scale: Pressable.small,
            shape: BorderRadius.circular(style.corner(7)),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: busy ? 0.08 : 0.16),
                borderRadius: BorderRadius.circular(style.corner(7)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(Icons.eject_rounded, size: 13, color: accent),
                  const SizedBox(width: 4),
                  Text(
                    busy
                        ? (zh ? '弹出中...' : 'Ejecting...')
                        : (zh ? '安全弹出' : 'Safe Eject'),
                    style: KitTypography.caption.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: accent,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
