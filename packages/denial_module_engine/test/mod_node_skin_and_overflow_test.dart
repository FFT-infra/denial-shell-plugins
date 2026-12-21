import 'dart:io';

import 'package:denial_design/kit_window_frame_spec.dart';
import 'package:denial_module_engine/mod_schema.dart';
import 'package:denial_module_engine/shell_manifest_reservations.dart';
import 'package:denial_module_engine/shell_surface_manifest.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('mod_node_skin_and_overflow_test: $message');
  }
}

void main() {
  // 1. KitModNode rich skinning fields round-trip cleanly through JSON.
  final xpStartButton = KitModNode(
    id: 'xp_start_btn',
    kind: KitModNodeKind.button,
    text: 'start',
    zhText: '开始',
    fontFamily: 'Franklin Gothic Medium',
    fontWeight: 'bold',
    cornerRadii: const <double>[0, 12, 12, 0],
    gradient: const <String, Object?>{
      'type': 'linear',
      'angle': 90,
      'colors': <String>['#FF63C95F', '#FF3C9B38', '#FF2E852A'],
      'stops': <double>[0.0, 0.5, 1.0],
    },
    bevel: const <String, Object?>{
      'highlight': '#B8FFFFFF',
      'shadow': '#99124610',
      'width': 1.5,
      'inset': false,
    },
    boxShadow: const <String, Object?>{
      'color': '#66000000',
      'blur': 4,
      'offsetX': 1,
      'offsetY': 1,
    },
    textShadow: const <String, Object?>{
      'color': '#CC0E400C',
      'blur': 1.5,
      'offsetY': 1,
    },
    nineSlice: const <String, Object?>{
      'image': 'assets/xp_start.png',
      'left': 10,
      'top': 4,
      'right': 24,
      'bottom': 26,
    },
    stateStyles: const <String, Object?>{
      'hover': <String, Object?>{'bg': '#FF4AB845'},
      'pressed': <String, Object?>{
        'bevel': <String, Object?>{'inset': true, 'width': 1.5},
      },
      'active': <String, Object?>{'opacity': 1.0},
    },
  );

  final roundTripped = KitModNode.fromJson(xpStartButton.toJson());
  _expect(
    roundTripped.fontFamily == 'Franklin Gothic Medium',
    'fontFamily survives round-trip',
  );
  _expect(
    roundTripped.cornerRadii.length == 4 &&
        roundTripped.cornerRadii[0] == 0.0 &&
        roundTripped.cornerRadii[1] == 12.0,
    'asymmetric cornerRadii survives round-trip',
  );
  _expect(
    roundTripped.gradient?['type'] == 'linear' &&
        (roundTripped.gradient?['colors'] as List).length == 3,
    'multi-stop gradient survives round-trip',
  );
  _expect(
    roundTripped.bevel?['inset'] == false &&
        roundTripped.boxShadow?['blur'] == 4 &&
        roundTripped.textShadow?['offsetY'] == 1,
    'bevel, boxShadow, and textShadow survive round-trip',
  );
  _expect(
    roundTripped.nineSlice?['image'] == 'assets/xp_start.png' &&
        roundTripped.stateStyles?['hover'] is Map &&
        roundTripped.stateStyles?['pressed'] is Map,
    'nineSlice and stateStyles survive round-trip',
  );

  // 2. Protruding Win7 taskbar: visual thickness=46px, reserveThickness=40px.
  final win7Manifest = ShellManifest(
    id: 'win7_aero_test',
    windowFrame: KitWindowFrameSpec.windows,
    surfaces: <ShellSurfaceSpec>[
      ShellSurfaceSpec(
        id: 'win7.taskbar',
        slot: 'primaryDock',
        role: ShellSurfaceRole.dock,
        placement: const ShellSurfacePlacementSpec.edge(
          edge: ShellSurfaceEdge.bottom,
          thickness: 46,
          reserveThickness: 40,
        ),
        lifecycle: const ShellSurfaceLifecycleSpec(reserveWorkArea: true),
        root: const KitModNode(
          id: 'win7_tb_root',
          kind: KitModNodeKind.row,
          children: <KitModNode>[
            KitModNode(
              id: 'win7_window_list',
              kind: KitModNodeKind.list,
              direction: 'horizontal',
              seriesExpr: 'windows.items',
              itemTemplate: KitModNode(
                id: 'win7_task_btn',
                kind: KitModNodeKind.button,
                text: '{{item.title}}',
              ),
            ),
          ],
        ),
      ),
    ],
  );

  final manifestRt = ShellManifest.fromJson(win7Manifest.toJson())!;
  _expect(
    manifestRt.windowFrame?.id == 'windows',
    'ShellManifest.windowFrame survives JSON round-trip',
  );
  _expect(
    manifestRt.surfaces.first.placement.thickness == 46.0 &&
        manifestRt.surfaces.first.placement.reserveThickness == 40.0,
    'placement.thickness and placement.reserveThickness survive round-trip',
  );

  final res = resolveManifestReservations(
    manifest: manifestRt,
    outputs: const <ShellOutputDescriptor>[
      ShellOutputDescriptor(
        name: 'DP-1',
        isPrimary: true,
        isActive: true,
        logicalWidth: 1920,
        logicalHeight: 1080,
      ),
    ],
  );
  final workArea = res.workAreaFor(
    const ShellOutputDescriptor(
      name: 'DP-1',
      isPrimary: true,
      isActive: true,
      logicalWidth: 1920,
      logicalHeight: 1080,
    ),
  );
  _expect(
    workArea.height == 1040.0,
    'workArea reserves 40px instead of 46px visual protrusion height (got ${workArea.height})',
  );

  stdout.writeln('All mod_node_skin_and_overflow_test cases passed.');
}
