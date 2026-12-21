/// Flutter UI extension registries and bootstrap hooks for standalone compiled
/// native Dart desktop plugins (`@Plugin()` + `@Provides(ShellNativeExtension)`).
///
/// Kept in its own library separate from pure-Dart `shell_native_extensions.dart`
/// so standalone pure-Dart engine unit tests stay free of Flutter imports while
/// compiled desktop packs gain full 120Hz Flutter Widget atoms, custom window
/// frame painters, and custom settings hub sections.
library;

import 'package:denial_design/kit_window_frame_spec.dart';
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/window_frames.dart'
    show ShellWindowFrameContext;
import 'package:flutter/widgets.dart';

import 'kit_presets.dart' show kitPreset;
import 'mod_atoms.dart';
import 'shell_native_extensions.dart';
import 'shell_surface_manifest.dart';

/// Custom native Flutter window frame widget builder registered by a compiled
/// desktop pack for a specific [KitWindowFrameSpec.id] (for example, a Windows
/// XP Luna 3D beveled frame or custom GLSL shader chrome).
typedef ShellNativeWindowFrameBuilder =
    Widget Function(
      BuildContext context, {
      required ShellWindowFrameContext frame,
      required KitWindowFrameSpec spec,
    });

/// Registered entry for a custom native window frame builder.
typedef ShellNativeWindowFrameEntry = ({
  ShellNativeWindowFrameBuilder builder,
  bool includeDefaultResizeZones,
});

/// Custom settings hub section builder registered by a compiled desktop pack.
/// Return `null` when the section does not apply to the active surface/bar.
typedef ShellNativeSettingsSectionBuilder =
    Widget? Function(
      BuildContext context, {
      required String hubId,
      required ShellSurfaceSpec? primaryBar,
    });

/// Registry of custom native window frame builders keyed by
/// [KitWindowFrameSpec.id].
class ShellNativeWindowFrameRegistry extends ChangeNotifier {
  ShellNativeWindowFrameRegistry._();

  final Map<String, ShellNativeWindowFrameEntry> _entries =
      <String, ShellNativeWindowFrameEntry>{};

  void register(
    String frameSpecId,
    ShellNativeWindowFrameBuilder builder, {
    bool includeDefaultResizeZones = true,
  }) {
    final cleanId = frameSpecId.trim();
    if (cleanId.isEmpty) return;
    _entries[cleanId] = (
      builder: builder,
      includeDefaultResizeZones: includeDefaultResizeZones,
    );
    notifyListeners();
  }

  bool unregister(String frameSpecId) {
    final removed = _entries.remove(frameSpecId.trim()) != null;
    if (removed) notifyListeners();
    return removed;
  }

  ShellNativeWindowFrameEntry? entryFor(String frameSpecId) =>
      _entries[frameSpecId.trim()];

  ShellNativeWindowFrameBuilder? builderFor(String frameSpecId) =>
      _entries[frameSpecId.trim()]?.builder;

  void resetForTest() {
    _entries.clear();
    notifyListeners();
  }
}

final ShellNativeWindowFrameRegistry shellNativeWindowFrames =
    ShellNativeWindowFrameRegistry._();

/// Registry of custom settings hub sections contributed by compiled native
/// desktop packs (e.g. a pack-specific bar editor section inside `bar` hub).
class ShellNativeSettingsSectionRegistry extends ChangeNotifier {
  ShellNativeSettingsSectionRegistry._();

  final Map<String, List<({String id, ShellNativeSettingsSectionBuilder build})>>
  _sectionsByHub =
      <String, List<({String id, ShellNativeSettingsSectionBuilder build})>>{};

  void register(
    String hubId,
    String sectionId,
    ShellNativeSettingsSectionBuilder builder,
  ) {
    final cleanHub = hubId.trim();
    final cleanSection = sectionId.trim();
    if (cleanHub.isEmpty || cleanSection.isEmpty) return;
    final list = _sectionsByHub.putIfAbsent(
      cleanHub,
      () => <({String id, ShellNativeSettingsSectionBuilder build})>[],
    );
    list.removeWhere((e) => e.id == cleanSection);
    list.add((id: cleanSection, build: builder));
    notifyListeners();
  }

  List<Widget> buildForHub(
    BuildContext context, {
    required String hubId,
    required ShellSurfaceSpec? primaryBar,
  }) {
    final entries = _sectionsByHub[hubId.trim()];
    if (entries == null || entries.isEmpty) return const <Widget>[];
    final out = <Widget>[];
    for (final entry in entries) {
      final widget = entry.build(
        context,
        hubId: hubId,
        primaryBar: primaryBar,
      );
      if (widget != null) out.add(widget);
    }
    return out;
  }

  void resetForTest() {
    _sectionsByHub.clear();
    notifyListeners();
  }
}

final ShellNativeSettingsSectionRegistry shellNativeSettingsSections =
    ShellNativeSettingsSectionRegistry._();

/// Flutter UI registration context handed to [ShellNativeUiExtension] packs
/// during shell startup after core atoms are registered.
class ShellNativeUiContext {
  const ShellNativeUiContext({
    required this.services,
    this.registerAtom = _defaultRegisterAtom,
    this.registerAtoms = _defaultRegisterAtoms,
    this.registerWindowFrameBuilder = _defaultRegisterWindowFrameBuilder,
    this.registerSettingsSection = _defaultRegisterSettingsSection,
  });

  final ShellServices services;
  final void Function(KitModAtomSpec spec) registerAtom;
  final void Function(Iterable<KitModAtomSpec> specs) registerAtoms;
  final void Function(
    String frameSpecId,
    ShellNativeWindowFrameBuilder builder, {
    bool includeDefaultResizeZones,
  })
  registerWindowFrameBuilder;
  final void Function(
    String hubId,
    String sectionId,
    ShellNativeSettingsSectionBuilder builder,
  )
  registerSettingsSection;

  static void _defaultRegisterAtom(KitModAtomSpec spec) =>
      kitModAtoms.registerAll(<KitModAtomSpec>[spec]);

  static void _defaultRegisterAtoms(Iterable<KitModAtomSpec> specs) =>
      kitModAtoms.registerAll(specs);

  static void _defaultRegisterWindowFrameBuilder(
    String frameSpecId,
    ShellNativeWindowFrameBuilder builder, {
    bool includeDefaultResizeZones = true,
  }) => shellNativeWindowFrames.register(
    frameSpecId,
    builder,
    includeDefaultResizeZones: includeDefaultResizeZones,
  );

  static void _defaultRegisterSettingsSection(
    String hubId,
    String sectionId,
    ShellNativeSettingsSectionBuilder builder,
  ) => shellNativeSettingsSections.register(hubId, sectionId, builder);
}

/// Optional UI extension interface implemented by compiled native Dart desktop
/// packs that contribute Flutter Widget atoms, custom window frame painters,
/// or custom settings sections alongside their pure-Dart [ShellNativeExtension]
/// metadata.
abstract interface class ShellNativeUiExtension
    implements ShellNativeExtension {
  void registerUi(ShellNativeUiContext context);
}

final Set<String> _appliedUiExtensionIds = <String>{};

/// Applies [ShellNativeUiExtension.registerUi] for all registered compiled
/// native extensions in deterministic ascending priority order.
int applyCompiledNativeUiExtensions(
  ShellServices services, {
  bool force = false,
}) {
  final ctx = ShellNativeUiContext(services: services);
  var applied = 0;
  for (final ext in shellNativeExtensions.extensions) {
    if (ext is! ShellNativeUiExtension) continue;
    if (!force && _appliedUiExtensionIds.contains(ext.id)) continue;
    ext.registerUi(ctx);
    _appliedUiExtensionIds.add(ext.id);
    applied++;
  }
  return applied;
}

/// Renders all custom settings sections registered by compiled native
/// `@Provides(ShellNativeExtension)` plugins for [hubId] (`appearance`, `bar`,
/// `dock`, `control_center`, `desktop`, `launcher`, `profiles`, `advanced`).
class ShellNativeSettingsSections extends StatefulWidget {
  const ShellNativeSettingsSections({required this.hubId, super.key});

  final String hubId;

  @override
  State<ShellNativeSettingsSections> createState() =>
      _ShellNativeSettingsSectionsState();
}

class _ShellNativeSettingsSectionsState
    extends State<ShellNativeSettingsSections> {
  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    shellNativeSettingsSections.addListener(_onChanged);
    shellManifestRegistry.addListener(_onChanged);
    kitPreset.addListener(_onChanged);
  }

  @override
  void dispose() {
    shellNativeSettingsSections.removeListener(_onChanged);
    shellManifestRegistry.removeListener(_onChanged);
    kitPreset.removeListener(_onChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeManifest = shellManifestRegistry.resolveActive(kitPreset.value);
    final primaryBar = activeManifest?.surfaceBySlot('primaryBar');
    final sections = shellNativeSettingsSections.buildForHub(
      context,
      hubId: widget.hubId,
      primaryBar: primaryBar,
    );
    if (sections.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: sections,
    );
  }
}
