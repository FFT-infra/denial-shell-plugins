import 'package:denial_design/kit_l10n.dart'
    show kitLocaleOverride, normalizeKitLocaleCode;
import 'package:denial_flutter_sdk/settings.dart'
    show ShellLocalePreference, shellSettingsProvider;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Bidirectional bridge synchronizing [kitLocaleOverride] with Denial's native
/// [ShellLocalePreference] (`shellSettingsProvider`).
class ShellHostLocaleBridge {
  ShellHostLocaleBridge({
    required this.ref,
    required this.isMounted,
  });

  final WidgetRef ref;
  final bool Function() isMounted;

  ProviderSubscription<ShellLocalePreference>? _hostSub;

  static String codeForPreference(ShellLocalePreference pref) => switch (pref) {
    ShellLocalePreference.system => '',
    ShellLocalePreference.english => 'en',
    ShellLocalePreference.simplifiedChinese => 'zh',
  };

  static ShellLocalePreference? preferenceForCode(String code) =>
      switch (normalizeKitLocaleCode(code)) {
        '' => ShellLocalePreference.system,
        'en' => ShellLocalePreference.english,
        'zh' => ShellLocalePreference.simplifiedChinese,
        _ => null,
      };

  void start() {
    kitLocaleOverride.registerHostSync(_pushToHost);
    _hostSub = ref.listenManual<ShellLocalePreference>(
      shellSettingsProvider.select((s) => s.localization.locale),
      (prev, next) {
        if (!isMounted() || prev == next) return;
        kitLocaleOverride.syncFromHost(codeForPreference(next));
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _reconcileOnStart());
  }

  void _pushToHost(String code) {
    if (!isMounted()) return;
    final pref = preferenceForCode(code);
    if (pref == null) return;
    final current = ref.read(shellSettingsProvider).localization.locale;
    if (current != pref) {
      ref.read(shellSettingsProvider.notifier).setLocalePreference(pref);
    }
  }

  void _reconcileOnStart() {
    if (!isMounted()) return;
    final hostPref = ref.read(shellSettingsProvider).localization.locale;
    final hostCode = codeForPreference(hostPref);
    final storedCode = kitLocaleOverride.value;
    if (hostPref != ShellLocalePreference.system) {
      if (storedCode != hostCode) {
        kitLocaleOverride.syncFromHost(hostCode);
      }
    } else if (storedCode.isNotEmpty) {
      final desired = preferenceForCode(storedCode);
      if (desired != null && desired != hostPref) {
        ref.read(shellSettingsProvider.notifier).setLocalePreference(desired);
      }
    }
  }

  void dispose() {
    _hostSub?.close();
    _hostSub = null;
    kitLocaleOverride.registerHostSync(null);
  }
}
