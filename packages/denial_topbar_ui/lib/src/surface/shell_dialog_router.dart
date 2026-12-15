import 'package:denial_design/kit_layer.dart'
    show closeKitDialog, closeKitPanel, showKitDialog;
import 'package:denial_design/kit_settings.dart' show showKitSettings;
import 'package:denial_design/tile_pack.dart' show TileSize;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart' show WifiNetwork;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show CcTilePagePartition;
import 'package:denial_module_engine/kit_module_schema.dart'
    show kitModules, shellSurfaceRuntime;
import 'package:denial_services/kit_requests.dart';
import 'package:denial_services/kit_system_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../l10n.dart';
import '../panels/about_dialog.dart';
import '../panels/control_gallery.dart';
import '../panels/dialogs.dart';
import '../panels/shell_notifications_hub.dart' show showCustomCcTileSheet;
import '../panels/wifi_join_dialog.dart';
import '../panels/world_clock_card.dart';
import '../system_menu_icon.dart';
import 'cc_layout_store.dart';

/// Unified Layer-4 modal dialog router (D4 primitive) bridging pure-JSON
/// `dialog.open`, `network.open_join_dialog`, and `power.confirm_action`
/// actions to Denial shell dialogs without embedding dialog logic in panels.
class ShellDialogRouter {
  const ShellDialogRouter({
    required this.ref,
    required this.services,
    required this.monitorId,
    this.openBarSettings,
  });

  final WidgetRef ref;
  final ShellServices services;
  final int monitorId;
  final void Function({String? pageId})? openBarSettings;

  void openSettings({String? pageId, String? tab, String? focusId}) {
    closeKitPanel();
    if (tab != null || focusId != null) {
      showKitSettings(ref: ref, page: pageId, tab: tab, focusId: focusId);
    } else if (openBarSettings != null) {
      openBarSettings!(pageId: pageId);
    } else {
      showKitSettings(ref: ref, page: pageId);
    }
  }

  void openSystemSettingsPage([String? page]) {
    closeKitPanel();
    ref
        .read(denialBridgeProvider)
        .launchApplication(kitSystemSettingsCommand(page: page));
  }

  void openAbout() {
    showKitDialog(
      ref: ref,
      width: AboutSystemDialog.width,
      builder: (context, close) => AboutSystemDialog(
        onMoreInfo: () => openSystemSettingsPage(KitSystemSettingsPages.about),
        onClose: close,
      ),
    );
  }

  void openForceQuit() {
    showKitDialog(
      ref: ref,
      width: ForceQuitDialog.width,
      builder: (context, close) =>
          ForceQuitDialog(services: services, onClose: close),
    );
  }

  void openWidgetGallery() {
    KitRequests.send(KitRequests.widgetGallery, monitorId: monitorId);
  }

  void openControlGallery() {
    final notifier = ref.read(barSettingsProvider.notifier);
    showControlGalleryDialog(
      ref: ref,
      onAdd: (id) {
        final cfg = resolveActiveCcLayoutConfig();
        notifier.save((s) {
          final cur = readCcControls(s, cfg);
          if (cur.contains(id)) return s;
          return writeCcControls(s, cfg, <String>[...cur, id]);
        });
      },
      onRemove: (id) {
        final cfg = resolveActiveCcLayoutConfig();
        notifier.save((s) => removeCcTile(s, cfg, id));
      },
      onResize: (id, size) {
        final cfg = resolveActiveCcLayoutConfig();
        notifier.save(
          (s) => writeCcTileSize(s, cfg, id, TileSize(size.w, size.h)),
        );
      },
      onCreateCustom: () {
        closeKitDialog(controlGalleryDialogKey);
        showCustomCcTileSheet(ref);
      },
      onEditCustom: (id) {
        closeKitDialog(controlGalleryDialogKey);
        showCustomCcTileSheet(ref, editingId: id);
      },
      onDeleteCustom: (id) {
        kitModules.remove(id);
        final cfg = resolveActiveCcLayoutConfig();
        notifier.save((s) => removeCcTile(s, cfg, id));
      },
      onDone: () {
        final cfg = resolveActiveCcLayoutConfig();
        notifier.save((s) {
          final cur = readCcControls(s, cfg);
          final pruned = CcTilePagePartition.removeEmptyPages(
            cur,
            maxItemsPerPage: cfg.pageCapacity,
          );
          return pruned.length == cur.length
              ? s
              : writeCcControls(s, cfg, pruned);
        });
        shellSurfaceRuntime.clearAllEditing();
      },
    );
  }

  void openWorldClockCities() {
    showWorldClockCityPickerDialog(ref: ref);
  }

  void openJoinWifi(WifiNetwork network) {
    showKitDialog(
      ref: ref,
      width: WifiJoinDialog.width,
      builder: (_, close) => WifiJoinDialog(network: network, onClose: close),
    );
  }

  void openConfirmPower(SessionPowerAction action) {
    final (title, label) = switch (action) {
      SessionPowerAction.reboot => (
        'Are you sure you want to restart now?',
        'Restart',
      ),
      SessionPowerAction.logout => (
        'Are you sure you want to log out now?',
        'Log Out',
      ),
      _ => ('Are you sure you want to shut down now?', 'Shut Down'),
    };
    final power = ref.read(sessionPowerProvider.notifier);
    final barSettings =
        ref.read(barSettingsProvider).value ?? BarSettings.defaults;
    showKitDialog(
      ref: ref,
      width: ConfirmDialog.width,
      builder: (context, close) => ConfirmDialog(
        mark: SystemMenuGlyph(
          iconId: barSettings.systemMenuIcon,
          ink: context.shellTheme.colors.textPrimary,
          colorful: barSettings.systemMenuIconColorful,
          customImagePath: barSettings.systemMenuIconPath,
          size: 52,
        ),
        title: context.tr(title),
        detail: context.tr('Open windows will be closed.'),
        action: context.tr(label),
        onClose: close,
        onConfirm: () async {
          await power.request(action);
          await power.confirm();
        },
      ),
    );
  }
}
