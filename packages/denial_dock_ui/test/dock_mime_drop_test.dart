import 'package:denial_dock_ui/src/dock_file_picker.dart';
import 'package:denial_dock_ui/src/dock_mime_drop.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('FAIL: $message');
  }
}

void main() {
  // 1. Subclass parsing + transitive inheritance + cycle safety.
  final subclasses = DockMimeDrop.parseSubclasses(const <String>[
    '# comment',
    'application/json text/plain',
    'text/markdown text/plain',
    'text/x-dart text/plain',
    'application/x-cycle-a application/x-cycle-b',
    'application/x-cycle-b application/x-cycle-a',
  ]);
  _expect(
    DockMimeDrop.inherits(
      'application/json',
      'text/plain',
      subclasses: subclasses,
    ),
    'application/json should inherit text/plain',
  );
  _expect(
    !DockMimeDrop.inherits(
      'application/x-cycle-a',
      'text/plain',
      subclasses: subclasses,
    ),
    'cycles in subclasses must terminate cleanly',
  );

  // 2. listsType: exact, wildcard, and inherited.
  _expect(
    DockMimeDrop.listsType(
      const <String>['image/*', 'text/plain'],
      'image/webp',
      subclasses: subclasses,
    ),
    'wildcard image/* should match image/webp',
  );
  _expect(
    DockMimeDrop.listsType(
      const <String>['text/plain'],
      'application/json',
      subclasses: subclasses,
    ),
    'text/plain should accept subtype application/json',
  );
  _expect(
    !DockMimeDrop.listsType(
      const <String>['image/*'],
      'application/pdf',
      subclasses: subclasses,
    ),
    'image/* must not match application/pdf',
  );

  // 3. opensFiles requires every dropped file to match.
  _expect(
    DockMimeDrop.opensFiles(
      const <String>['image/*', 'text/plain'],
      const <String>['image/png', 'text/markdown'],
      subclasses: subclasses,
    ),
    'opensFiles should succeed when all files match',
  );
  _expect(
    !DockMimeDrop.opensFiles(
      const <String>['image/*'],
      const <String>['image/png', 'application/pdf'],
      subclasses: subclasses,
    ),
    'opensFiles should fail when any file does not match',
  );
  _expect(
    !DockMimeDrop.opensFiles(
      const <String>['image/*'],
      const <String>[],
      subclasses: subclasses,
    ),
    'opensFiles must reject empty file list',
  );

  // 4. Desktop entry parsing ignores [Desktop Action ...] sections.
  final entry = DockMimeDrop.parseDesktopEntry(const <String>[
    '[Desktop Entry]',
    'Name=Editor',
    'Exec=/usr/bin/editor --reuse %F',
    'MimeType=text/plain;application/json;',
    '[Desktop Action new-window]',
    'Exec=/usr/bin/editor --new',
  ]);
  _expect(entry != null, 'desktop entry should parse');
  _expect(entry!.exec == '/usr/bin/editor --reuse %F', 'main Exec preserved');
  _expect(entry.mimeTypes.length == 2, 'two mime types parsed');

  // 5. Exec expansion (%F, %U, fallback append).
  final expandedF = DockMimeDrop.expandExec(entry.exec, const <String>[
    '/tmp/a.txt',
    '/tmp/b.json',
  ]);
  _expect(
    expandedF.length == 4 &&
        expandedF[0] == '/usr/bin/editor' &&
        expandedF[2] == '/tmp/a.txt' &&
        expandedF[3] == '/tmp/b.json',
    '%F should expand all paths',
  );
  final expandedU = DockMimeDrop.expandExec('viewer %u', const <String>[
    '/tmp/hello world.png',
  ]);
  _expect(
    expandedU.length == 2 &&
        expandedU[1] == 'file:///tmp/hello%20world.png',
    '%u should encode file URI',
  );
  final expandedFallback = DockMimeDrop.expandExec(
    'app --flag',
    const <String>['/tmp/x.pdf'],
  );
  _expect(
    expandedFallback.length == 3 && expandedFallback.last == '/tmp/x.pdf',
    'missing field code should append paths',
  );

  // 6. Display label derivation.
  _expect(
    DockFilePicker.displayLabel('/home/user/Downloads/') == 'Downloads',
    'trailing slash stripped for folder label',
  );
  _expect(
    DockFilePicker.displayLabel('/') == '/',
    'root path stays /',
  );

  // 7. Sync MIME inference & drop acceptance rules.
  _expect(
    DockMimeDrop.guessMimeTypeSync('/tmp/photo.png') == 'image/png' &&
        DockMimeDrop.guessMimeTypeSync('/tmp/doc.unknownext') == null,
    'guessMimeTypeSync maps known extensions and leaves unknowns null',
  );
  _expect(
    DockMimeDrop.acceptsDroppedMime(
          entry,
          'application/json',
          subclasses: subclasses,
        ) &&
        DockMimeDrop.acceptsDroppedMime(
          entry,
          'text/markdown',
          subclasses: subclasses,
        ) &&
        !DockMimeDrop.acceptsDroppedMime(
          entry,
          'image/png',
          subclasses: subclasses,
        ) &&
        DockMimeDrop.acceptsDroppedMime(
          const DesktopDropEntry(exec: 'term %F', mimeTypes: <String>[]),
          'application/pdf',
          subclasses: subclasses,
        ) &&
        DockMimeDrop.acceptsDroppedMime(
          entry,
          null,
          subclasses: subclasses,
        ),
    'acceptsDroppedMime checks MIME/inheritance while allowing generic tools and unknown extensions',
  );
}
