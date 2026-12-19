import 'dart:io';

import 'package:denial_services/outbound_drag_helpers.dart';

void _expect(bool cond, String msg) {
  if (!cond) {
    stderr.writeln('FAIL: $msg');
    exit(1);
  }
}

void main() {
  _expect(isDragImagePath('/tmp/shot.PNG'), 'uppercase PNG recognized');
  _expect(isDragImagePath('/tmp/photo.webp'), 'webp recognized');
  _expect(!isDragImagePath('/tmp/notes.md'), 'markdown rejected as image');
  _expect(
    dragImageMimeForPath('/tmp/photo.jpeg') == 'image/jpeg',
    'jpeg mime inferred',
  );
  _expect(
    dragImageMimeForPath('/tmp/doc.pdf') == null,
    'non-image mime returns null',
  );

  final uriList = encodeDragUriList(<String>[
    '/tmp/a.png',
    '/tmp/b space.txt',
    '/tmp/a.png',
    '   ',
  ]);
  _expect(
    uriList == 'file:///tmp/a.png\r\nfile:///tmp/b%20space.txt\r\n',
    'encodeDragUriList deduplicates and encodes RFC 2483 URI list',
  );

  _expect(
    mergeDroppedNoteText('First', text: 'Second') == 'First\nSecond',
    'mergeDroppedNoteText appends text on new line',
  );
  _expect(
    mergeDroppedNoteText(
          '',
          filePaths: const <String>['/tmp/a.pdf', '/tmp/b.png'],
        ) ==
        '/tmp/a.pdf\n/tmp/b.png',
    'mergeDroppedNoteText joins dropped file paths',
  );

  final todos = parseDroppedTodoTitles(
    '- [ ] Buy milk\n* Call Alex\n1. Ship release\n\nPlain task',
  );
  _expect(
    todos.join('|') == 'Buy milk|Call Alex|Ship release|Plain task',
    'parseDroppedTodoTitles strips list bullets and blank lines',
  );

  _expect(
    extractDroppedImagePath(
          filePaths: const <String>['/tmp/readme.md', '/tmp/sunset.jpg'],
        ) ==
        '/tmp/sunset.jpg',
    'extractDroppedImagePath skips non-images and picks first image',
  );
  _expect(
    extractDroppedImagePath(
          uris: <Uri>[Uri.file('/tmp/notes.txt'), Uri.file('/tmp/wall.png')],
        ) ==
        '/tmp/wall.png',
    'extractDroppedImagePath resolves file:// image URIs',
  );

  // Velocity- and edge-gated unified external-app handoff heuristic.
  _expect(
    shouldArmExternalDragHandoff(
      pointerX: 600,
      pointerY: 420,
      originX: 1200,
      originY: 920,
      screenTop: 0,
      screenBottom: 1080,
      speedPxPerSec: 180,
      hasShellHover: false,
      overExternalWindow: true,
    ),
    'slow aiming over external window arms seamless Wayland handoff',
  );
  _expect(
    shouldArmExternalDragHandoff(
      pointerX: 600,
      pointerY: 420,
      originX: 1200,
      originY: 920,
      screenTop: 0,
      screenBottom: 1080,
      speedPxPerSec: 420,
      hasShellHover: false,
      overExternalWindow: true,
    ),
    'natural aiming speed into file manager arms Wayland handoff promptly',
  );
  _expect(
    !shouldArmExternalDragHandoff(
      pointerX: 600,
      pointerY: 420,
      originX: 1200,
      originY: 920,
      screenTop: 0,
      screenBottom: 1080,
      speedPxPerSec: 720,
      hasShellHover: false,
      overExternalWindow: true,
    ),
    'fast transit across maximized window toward Island does not hand off',
  );
  _expect(
    !shouldArmExternalDragHandoff(
      pointerX: 600,
      pointerY: 36,
      originX: 600,
      originY: 500,
      screenTop: 0,
      screenBottom: 1080,
      speedPxPerSec: 40,
      hasShellHover: false,
      overExternalWindow: true,
    ),
    'top shell safe zone blocks accidental external handoff',
  );
  _expect(
    !shouldArmExternalDragHandoff(
      pointerX: 600,
      pointerY: 1010,
      originX: 600,
      originY: 500,
      screenTop: 0,
      screenBottom: 1080,
      speedPxPerSec: 40,
      hasShellHover: false,
      overExternalWindow: true,
    ),
    'bottom Dock safe zone blocks accidental external handoff',
  );
  _expect(
    !shouldArmExternalDragHandoff(
      pointerX: 600,
      pointerY: 420,
      originX: 1200,
      originY: 920,
      screenTop: 0,
      screenBottom: 1080,
      speedPxPerSec: 40,
      hasShellHover: true,
      overExternalWindow: true,
    ),
    'active shell drop target hover blocks external handoff',
  );

  stdout.writeln('All outbound drag and desktop drop helper tests passed.');
}
