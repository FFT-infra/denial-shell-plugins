import 'package:denial_services/mime_icon_resolver.dart';

import 'dock_stack_thumbs.dart' show dockThumbsRevision;

/// Dock-side adapter over Layer-2 [MimeIconResolver] that forwards icon-theme
/// indexing updates onto [dockThumbsRevision].
abstract final class DockMimeIcons {
  static String? iconPathCached(String filePath) =>
      MimeIconResolver.iconPathCached(filePath);

  static Future<void> request(Iterable<String> paths) =>
      MimeIconResolver.request(
        paths,
        onResolved: dockThumbsRevision.notify,
      );

  static Map<String, String> parseGlobs2(String content) =>
      MimeIconResolver.parseGlobs2(content);

  static List<String> iconCandidates(String mime) =>
      MimeIconResolver.iconCandidates(mime);
}
