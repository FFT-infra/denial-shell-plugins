import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import 'dock_extras_item.dart';
import 'dock_icon.dart';
import 'dock_mac_icons.dart';
import 'dock_mime_icons.dart';
import 'dock_pile.dart';
import 'dock_settings.dart';
import 'dock_stack_files.dart';
import 'dock_stack_thumbs.dart';
import 'dock_stack_view.dart' show stackFileColor, stackFileIcon;

/// Stateless lifted drag artwork for a pinned Dock file (real thumbnail or MIME
/// card in macOS look, accent tile in Denial look).
class DockFileDragArtwork extends StatelessWidget {
  const DockFileDragArtwork({
    required this.file,
    required this.size,
    required this.appearance,
    super.key,
  });

  final DockFile file;
  final double size;
  final DockAppearance appearance;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final ext = DockStackFiles.extensionOf(file.path);
    final art = DockFileArt(
      path: file.path,
      preview: DockStackThumbs.preview(file.path),
      icon: stackFileIcon(ext),
      color: stackFileColor(ext),
      size: size,
    );
    if (appearance == DockAppearance.macos) {
      return SizedBox(width: size, height: size, child: art);
    }
    return DockTile(size: size, accent: theme.kitAccent, child: art);
  }
}

/// Stateless lifted drag artwork for a pinned Dock folder (authentic macOS
/// folder or cached 3-card stack pile, or Denial accent tile).
class DockFolderDragArtwork extends StatelessWidget {
  const DockFolderDragArtwork({
    required this.folder,
    required this.size,
    required this.appearance,
    this.showHiddenFiles = false,
    super.key,
  });

  final DockFolder folder;
  final double size;
  final DockAppearance appearance;
  final bool showHiddenFiles;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    if (appearance != DockAppearance.macos) {
      return DockTile(
        size: size,
        accent: theme.kitAccent,
        child: Icon(
          Icons.folder_rounded,
          size: size * 0.46,
          color: theme.kitAccent,
        ),
      );
    }
    final previews = <DockStackPreview>[];
    if (folder.stacked) {
      final entries = DockStackFiles.list(
        folder.path,
        sort: folder.sort,
        order: folder.order,
        includeHidden: showHiddenFiles,
      ).take(DockPile.count);
      for (final entry in entries) {
        final thumbPath = entry.isDirectory
            ? null
            : DockStackThumbs.preview(entry.path);
        previews.add(
          DockStackPreview(
            folder: entry.isDirectory,
            filePath: entry.isDirectory ? null : entry.path,
            mimeIconPath: entry.isDirectory
                ? null
                : DockMimeIcons.iconPathCached(entry.path),
            extension: entry.isDirectory ? null : entry.extension,
            path: thumbPath,
            aspectRatio: thumbPath == null
                ? null
                : DockStackThumbs.aspectRatioCached(thumbPath),
            icon: entry.isDirectory ? null : stackFileIcon(entry.extension),
            color: entry.isDirectory ? null : stackFileColor(entry.extension),
          ),
        );
      }
    }
    return DockStackIcon(
      size: size,
      previews: previews,
      folderPath: folder.path,
    );
  }
}

/// Stateless lifted drag artwork for a pinned custom Dock shortcut.
class DockShortcutDragArtwork extends StatelessWidget {
  const DockShortcutDragArtwork({
    required this.shortcut,
    required this.size,
    super.key,
  });

  final DockCustomShortcut shortcut;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final icon = shortcut.isUrl && shortcut.iconName == 'terminal'
        ? Icons.public_rounded
        : dockShortcutIcon(shortcut.iconName);
    return DockTile(
      size: size,
      accent: theme.kitAccent,
      child: Icon(icon, size: size * 0.46, color: theme.kitAccent),
    );
  }
}
