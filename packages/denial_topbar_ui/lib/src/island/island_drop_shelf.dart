import 'dart:async';
import 'dart:io';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/drops.dart';
import 'package:denial_services/detached_run.dart' show spawnDetachedFireAndForget;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'island_skin.dart';

/// Supported MIME types accepted by the Dynamic Island drop shelf.
const List<String> islandDropMimeTypes = <String>[
  'text/uri-list',
  'text/plain',
  'text/plain;charset=utf-8',
];

/// A file, folder, or text snippet temporarily stashed on the Dynamic Island.
@immutable
class IslandDropShelfItem {
  const IslandDropShelfItem({
    required this.id,
    required this.label,
    this.path,
    this.text,
    this.isDirectory = false,
  });

  final String id;
  final String label;
  final String? path;
  final String? text;
  final bool isDirectory;

  bool get isFile => path != null && path!.isNotEmpty;
}

/// Extracts normalized shelf entries from dropped Wayland URIs or plain text.
List<IslandDropShelfItem> extractIslandDropItems({
  Iterable<Uri> uris = const <Uri>[],
  String? text,
  bool Function(String path)? isDirectoryCheck,
}) {
  final dirCheck =
      isDirectoryCheck ??
      (String p) {
        try {
          return FileSystemEntity.isDirectorySync(p);
        } on Object {
          return false;
        }
      };
  final items = <IslandDropShelfItem>[];
  final seen = <String>{};
  for (final uri in uris) {
    if (uri.scheme == 'file') {
      String? filePath;
      try {
        filePath = uri.toFilePath();
      } on Object {
        filePath = null;
      }
      if (filePath == null || filePath.isEmpty || !seen.add('file:$filePath')) {
        continue;
      }
      final trimmed = filePath.endsWith('/') && filePath.length > 1
          ? filePath.substring(0, filePath.length - 1)
          : filePath;
      final slash = trimmed.lastIndexOf('/');
      final base = slash >= 0 ? trimmed.substring(slash + 1) : trimmed;
      items.add(
        IslandDropShelfItem(
          id: 'file:$trimmed',
          label: base.isEmpty ? trimmed : base,
          path: trimmed,
          isDirectory: dirCheck(trimmed),
        ),
      );
    } else if (uri.toString().trim().isNotEmpty) {
      final raw = uri.toString().trim();
      if (!seen.add('uri:$raw')) continue;
      items.add(
        IslandDropShelfItem(
          id: 'uri:$raw',
          label: uri.host.isNotEmpty ? uri.host : raw,
          text: raw,
        ),
      );
    }
  }
  if (items.isEmpty && text != null) {
    final cleaned = text.trim();
    if (cleaned.isNotEmpty) {
      final lines = cleaned
          .split(RegExp(r'\r?\n'))
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty && !l.startsWith('#'))
          .toList();
      final looksLikeUris =
          lines.isNotEmpty && lines.every((l) => l.startsWith('file://'));
      if (looksLikeUris) {
        final parsed = <Uri>[
          for (final l in lines)
            if (Uri.tryParse(l) case final u?) u,
        ];
        if (parsed.isNotEmpty) {
          return extractIslandDropItems(
            uris: parsed,
            isDirectoryCheck: dirCheck,
          );
        }
      }
      final singleLine = cleaned.replaceAll(RegExp(r'\s+'), ' ');
      final preview = singleLine.length > 36
          ? '${singleLine.substring(0, 36)}...'
          : singleLine;
      items.add(
        IslandDropShelfItem(
          id: 'text:${cleaned.hashCode}:${cleaned.length}',
          label: preview,
          text: cleaned,
        ),
      );
    }
  }
  return items;
}

/// Global temporary file/snippet drop shelf owned by the Dynamic Island.
class IslandDropShelfStore extends ChangeNotifier {
  static const int maxItems = 12;

  final List<IslandDropShelfItem> _items = <IslandDropShelfItem>[];

  List<IslandDropShelfItem> get items =>
      List<IslandDropShelfItem>.unmodifiable(_items);
  bool get isNotEmpty => _items.isNotEmpty;
  int get length => _items.length;

  int stashDrop(ApplicationDrop drop) {
    final extracted = extractIslandDropItems(uris: drop.uris, text: drop.text);
    return addItems(extracted);
  }

  int addItems(Iterable<IslandDropShelfItem> incoming) {
    var added = 0;
    for (final item in incoming) {
      _items.removeWhere((existing) => existing.id == item.id);
      _items.insert(0, item);
      added++;
    }
    if (_items.length > maxItems) {
      _items.removeRange(maxItems, _items.length);
    }
    if (added > 0) notifyListeners();
    return added;
  }

  void removeById(String id) {
    final before = _items.length;
    _items.removeWhere((item) => item.id == id);
    if (_items.length != before) notifyListeners();
  }

  void clear() {
    if (_items.isEmpty) return;
    _items.clear();
    notifyListeners();
  }
}

/// Singleton Dynamic Island drop shelf shared across outputs.
final IslandDropShelfStore islandDropShelf = IslandDropShelfStore();

/// Wraps the Dynamic Island interactive body as a native Wayland drop target
/// that accepts files, folders, and text snippets.
class IslandDropTargetWrapper extends StatelessWidget {
  const IslandDropTargetWrapper({
    required this.radius,
    required this.accent,
    required this.onDrop,
    required this.child,
    super.key,
  });

  final double radius;
  final Color accent;
  final ValueChanged<ApplicationDrop> onDrop;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ApplicationDropTarget(
      mimeTypes: islandDropMimeTypes,
      onDrop: onDrop,
      builder: (context, hovered) {
        if (!hovered) return child;
        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            child,
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(radius),
                    border: Border.all(
                      color: accent.withValues(alpha: 0.85),
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Compact horizontal drop shelf rendered inside the expanded Island home card
/// whenever files or snippets are stashed.
class IslandDropShelfStrip extends StatelessWidget {
  const IslandDropShelfStrip({
    required this.store,
    this.onAfterOpen,
    super.key,
  });

  final IslandDropShelfStore store;
  final VoidCallback? onAfterOpen;

  void _openItem(IslandDropShelfItem item) {
    final path = item.path;
    if (path != null && path.isNotEmpty) {
      unawaited(spawnDetachedFireAndForget('gio', <String>['open', path]));
      onAfterOpen?.call();
      return;
    }
    final text = item.text;
    if (text != null && text.isNotEmpty) {
      unawaited(Clipboard.setData(ClipboardData(text: text)));
    }
  }

  void _copyItem(IslandDropShelfItem item) {
    final payload = item.path ?? item.text ?? '';
    if (payload.isEmpty) return;
    unawaited(Clipboard.setData(ClipboardData(text: payload)));
  }

  @override
  Widget build(BuildContext context) {
    final skin = IslandSkin.of(context);
    final zh = kitIsChinese(context);
    final items = store.items;
    if (items.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 36,
      child: Row(
        children: <Widget>[
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (context, index) {
                final item = items[index];
                return Container(
                  constraints: const BoxConstraints(maxWidth: 168),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: skin.plate,
                    borderRadius: BorderRadius.circular(skin.corner(10, 32)),
                    border: skin.controlLine == null
                        ? null
                        : Border.all(color: skin.controlLine!),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Pressable(
                        onTap: () => _openItem(item),
                        scale: Pressable.small,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Icon(
                              item.isDirectory
                                  ? KitIcons.folder
                                  : item.isFile
                                  ? KitIcons.doc
                                  : KitIcons.clipboard,
                              size: 12.5,
                              color: skin.accent,
                            ),
                            const SizedBox(width: 5),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 96),
                              child: Text(
                                item.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: BarType.islandCaption.copyWith(
                                  fontSize: 11.5,
                                  color: skin.ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      Pressable(
                        onTap: () => _copyItem(item),
                        scale: Pressable.small,
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: Icon(
                            KitIcons.clipboard,
                            size: 11,
                            color: skin.dim,
                          ),
                        ),
                      ),
                      Pressable(
                        onTap: () => store.removeById(item.id),
                        scale: Pressable.small,
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: Icon(
                            KitIcons.xmark,
                            size: 10.5,
                            color: skin.dim,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: 6),
          Pressable(
            onTap: store.clear,
            scale: Pressable.small,
            child: Container(
              height: 30,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: skin.plate,
                borderRadius: BorderRadius.circular(skin.corner(10, 30)),
              ),
              child: Text(
                zh ? '清空' : 'Clear',
                style: BarType.islandCaption.copyWith(
                  fontSize: 11,
                  color: skin.dim,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
