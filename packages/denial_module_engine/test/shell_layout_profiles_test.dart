import 'dart:io';

import 'package:denial_design/kit_desktop_widgets.dart';
import 'package:denial_design/kit_store.dart';
import 'package:denial_module_engine/kit_module_schema.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('shell_layout_profiles_test failed: $message');
  }
}

void main() {
  final tmpDir = Directory.systemTemp.createTempSync('layout_profiles_');
  try {
    final storeFile = File('${tmpDir.path}/denial_shell_kit.json');
    final kit = KitStore(storeFile);
    final store = ShellLayoutProfilesStore(store: kit);

    // 1. Starter built-in profiles exist with distinct bilingual names & snapshots.
    _expect(
      store.builtInProfiles.length == 3,
      'has 3 built-in starter spatial layout profiles',
    );
    _expect(
      store.byId('builtin.dual_workstation') != null &&
          store.byId('builtin.focused_single') != null &&
          store.byId('builtin.touch_minimal') != null,
      'all built-in profile IDs resolve cleanly',
    );
    _expect(
      store.byId('builtin.dual_workstation')!.localizedName(chinese: true) ==
          '办公双屏',
      'Chinese localization resolves cleanly',
    );
    _expect(
      !store.deleteProfile('builtin.dual_workstation'),
      'built-in profiles cannot be deleted',
    );

    // 2. Strips theme/palette/wallpaper keys to preserve user styling.
    final tainted = ShellLayoutProfile.sanitizeSnapshot(<String, Object?>{
      'barModeKey': 'shown',
      'dockEnabled': false,
      'look': 'mac',
      'palette': <String, Object?>{'accent': 0xff112233},
      'wallpaper': '/tmp/wp.jpg',
      'materialOverrides': <String, Object?>{'glassFrost': 0.9},
      'barLayout': <String, Object?>{
        'shape': 'floating',
        'barHeight': 32.0,
        'theme': 'dark',
        'accentColor': 0xff00ff00,
      },
      'desktopWidgets': <Map<String, Object?>>[
        const KitDesktopWidgetItem(
          id: 'w1',
          kind: KitDesktopWidgetKind.clock,
          title: 'Clock',
          outputName: 'DP-1',
        ).toJson(),
      ],
    });
    _expect(
      !tainted.containsKey('look') &&
          !tainted.containsKey('palette') &&
          !tainted.containsKey('wallpaper') &&
          !tainted.containsKey('materialOverrides'),
      'top-level theme/palette/wallpaper keys are excluded',
    );
    final sanitizedBarLayout = tainted['barLayout'] as Map<String, Object?>?;
    _expect(
      sanitizedBarLayout != null &&
          sanitizedBarLayout['shape'] == 'floating' &&
          !sanitizedBarLayout.containsKey('theme') &&
          !sanitizedBarLayout.containsKey('accentColor'),
      'nested theme/accent keys are stripped while keeping structural keys',
    );

    // 3. Full user CRUD + active profile persistence round-trip.
    var notifyCount = 0;
    store.addListener(() => notifyCount++);

    final saved = store.saveProfile(
      name: 'Coding Triple Screen',
      zhName: '编程三屏',
      description: 'Side vertical bar + hidden Dock + system vitals widget.',
      snapshot: tainted,
    );
    _expect(
      !saved.builtIn &&
          store.userProfiles.length == 1 &&
          store.activeProfileId == saved.id &&
          notifyCount >= 1,
      'saveProfile creates user profile and marks it active',
    );

    // Attempt to save using a built-in ID allocates a fresh user ID.
    final forked = store.saveProfile(
      id: 'builtin.dual_workstation',
      name: 'My Dual Mod',
      snapshot: tainted,
    );
    _expect(
      forked.id != 'builtin.dual_workstation' && store.userProfiles.length == 2,
      'cannot overwrite built-in profile IDs',
    );

    _expect(
      store.renameProfile(saved.id, 'Ultrawide Coding', nextZhName: '带鱼屏编程'),
      'renameProfile succeeds on user profile',
    );
    _expect(
      store.byId(saved.id)?.localizedName(chinese: true) == '带鱼屏编程',
      'renamed Chinese label updated',
    );

    // Reload into a separate ShellLayoutProfilesStore backed by same file.
    final reloaded = ShellLayoutProfilesStore(
      store: KitStore(File(storeFile.path)),
    );
    _expect(
      reloaded.userProfiles.length == 2 &&
          reloaded.activeProfileId == forked.id &&
          reloaded.byId(saved.id) == store.byId(saved.id),
      'user profiles and activeProfileId persist cleanly across reloads',
    );

    // Delete & clear active fallback.
    _expect(reloaded.deleteProfile(forked.id), 'deleteProfile removes user item');
    _expect(
      reloaded.activeProfileId == null && reloaded.userProfiles.length == 1,
      'deleting active profile resets activeProfileId to null',
    );
  } finally {
    if (tmpDir.existsSync()) {
      tmpDir.deleteSync(recursive: true);
    }
  }
}
