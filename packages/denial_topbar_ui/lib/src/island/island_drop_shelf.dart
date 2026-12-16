import 'dart:async';
import 'dart:io';

import 'package:denial_design/kit_haptics.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/drops.dart';
import 'package:denial_flutter_sdk/system_services.dart'
    show clipboardHistoryServiceProvider;
import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellDragPayload,
        ShellDragPayloadKind,
        ShellDragPoint,
        ShellDropAction,
        shellCrossSurfaceDragBus;
import 'package:denial_services/detached_run.dart'
    show resolveCommandPath, spawnDetachedFireAndForget;
import 'package:denial_services/outbound_drag.dart' show ShellOutboundDrag;
import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/material.dart' show Tooltip;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'island_skin.dart';

/// Supported MIME types accepted by the Dynamic Island drop shelf.
const List<String> islandDropMimeTypes = <String>[
  'text/uri-list',
  'image/png',
  'image/jpeg',
  'image/webp',
  'text/plain',
  'text/plain;charset=utf-8',
];

bool? _localSendAvailableCache;

bool _hasLocalSend() =>
    _localSendAvailableCache ??= resolveCommandPath('localsend') != null;

/// Persists dropped raw image [bytes] with [mimeType] into the shell drop-shelf
/// cache directory so it becomes a previewable, draggable local file.
String? persistDroppedImageBytes(
  List<int> bytes, {
  required String mimeType,
  Directory? cacheDir,
  DateTime? now,
}) {
  if (bytes.isEmpty) return null;
  final ext = switch (mimeType.toLowerCase()) {
    'image/jpeg' || 'image/jpg' => 'jpg',
    'image/webp' => 'webp',
    'image/gif' => 'gif',
    _ => 'png',
  };
  final Directory targetDir;
  if (cacheDir != null) {
    targetDir = cacheDir;
  } else {
    final xdgCache = Platform.environment['XDG_CACHE_HOME']?.trim() ?? '';
    final home = Platform.environment['HOME']?.trim() ?? '/tmp';
    final base = xdgCache.isNotEmpty ? xdgCache : '$home/.cache';
    targetDir = Directory('$base/denial-shell/drop-shelf');
  }
  try {
    if (!targetDir.existsSync()) {
      targetDir.createSync(recursive: true);
    }
    final ts = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final path = '${targetDir.path}/drop-$ts.$ext';
    File(path).writeAsBytesSync(bytes, flush: true);
    return path;
  } on Object {
    return null;
  }
}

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
  bool get isImage => isFile && ShellOutboundDrag.isImagePath(path!);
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

  int stashDrop(ApplicationDrop drop, {Directory? cacheDir}) {
    final extracted = extractIslandDropItems(uris: drop.uris, text: drop.text);
    if (extracted.isNotEmpty) {
      return addItems(extracted);
    }
    if (drop.mimeType.toLowerCase().startsWith('image/') &&
        drop.data.isNotEmpty) {
      final saved = persistDroppedImageBytes(
        drop.data,
        mimeType: drop.mimeType,
        cacheDir: cacheDir,
      );
      if (saved != null) {
        return stashPaths(<String>[saved]);
      }
    }
    return 0;
  }

  int stashPaths(Iterable<String> paths) {
    final uris = <Uri>[
      for (final raw in paths)
        if (raw.trim().isNotEmpty) Uri.file(raw.trim()),
    ];
    if (uris.isEmpty) return 0;
    return addItems(extractIslandDropItems(uris: uris));
  }

  int stashText(String text) {
    if (text.trim().isEmpty) return 0;
    return addItems(extractIslandDropItems(text: text));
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

/// Wraps the Dynamic Island interactive body as both a native Wayland drop
/// target and a visual welcome target during external or internal shell drags.
class IslandDropTargetWrapper extends StatefulWidget {
  const IslandDropTargetWrapper({
    required this.radius,
    required this.accent,
    required this.onDrop,
    required this.child,
    this.externalHighlight = false,
    this.compactPrompt = false,
    this.onDragSpringOpen,
    super.key,
  });

  final double radius;
  final Color accent;
  final ValueChanged<ApplicationDrop> onDrop;
  final Widget child;
  final bool externalHighlight;
  final bool compactPrompt;
  final VoidCallback? onDragSpringOpen;

  @override
  State<IslandDropTargetWrapper> createState() =>
      _IslandDropTargetWrapperState();
}

class _IslandDropTargetWrapperState extends State<IslandDropTargetWrapper> {
  Timer? _springTimer;
  bool _lastHovered = false;

  @override
  void dispose() {
    _springTimer?.cancel();
    super.dispose();
  }

  void _syncSpring(bool hovered) {
    if (hovered == _lastHovered) return;
    _lastHovered = hovered;
    _springTimer?.cancel();
    _springTimer = null;
    if (hovered && widget.onDragSpringOpen != null) {
      _springTimer = Timer(const Duration(milliseconds: 360), () {
        if (mounted && _lastHovered) {
          widget.onDragSpringOpen?.call();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    return ApplicationDropTarget(
      mimeTypes: islandDropMimeTypes,
      onDrop: (drop) {
        _springTimer?.cancel();
        _springTimer = null;
        widget.onDrop(drop);
      },
      builder: (context, nativeHovered) {
        final active = nativeHovered || widget.externalHighlight;
        _syncSpring(active);
        if (!active && !widget.compactPrompt) return widget.child;
        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            widget.child,
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: widget.accent.withValues(
                      alpha: active ? 0.16 : 0.07,
                    ),
                    borderRadius: BorderRadius.circular(widget.radius),
                    border: Border.all(
                      color: widget.accent.withValues(
                        alpha: active ? 0.88 : 0.42,
                      ),
                      width: active ? 1.5 : 1.0,
                    ),
                  ),
                  child: widget.compactPrompt
                      ? Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Icon(
                                KitIcons.plus,
                                size: 12,
                                color: widget.accent,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                zh ? '拖放到此暂存' : 'Drop to Stash',
                                style: BarType.islandCaption.copyWith(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xffffffff),
                                ),
                              ),
                            ],
                          ),
                        )
                      : null,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Compact bidirectional drop shelf rendered inside the expanded Island home
/// card whenever files or snippets are stashed.
///
/// Users can tap to open, drag any chip directly onto Dock apps, Dock folders,
/// Dock Trash, Workspaces, or Desktop widgets via [shellCrossSurfaceDragBus],
/// or drag from the outbound arrow handle into any Wayland / XWayland app via
/// [ShellOutboundDrag].
class IslandDropShelfStrip extends ConsumerWidget {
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

  void _shareViaLocalSend(IslandDropShelfItem item) {
    final path = item.path;
    if (path == null || path.isEmpty) return;
    unawaited(spawnDetachedFireAndForget('localsend', <String>[path]));
    onAfterOpen?.call();
  }

  Future<void> _startOutboundDrag(
    WidgetRef ref,
    IslandDropShelfItem item,
  ) async {
    final service = ref.read(clipboardHistoryServiceProvider);
    final ok = item.isFile
        ? await ShellOutboundDrag.startForFiles(service, <String>[item.path!])
        : (item.text != null && item.text!.isNotEmpty
              ? await ShellOutboundDrag.startForText(service, item.text!)
              : false);
    if (ok) {
      KitHaptics.click();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final skin = IslandSkin.of(context);
    final zh = kitIsChinese(context);
    final items = store.items;
    if (items.isEmpty) return const SizedBox.shrink();
    final hasLocalSend = _hasLocalSend();
    return SizedBox(
      height: 42,
      child: Row(
        children: <Widget>[
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (context, index) {
                final item = items[index];
                return _IslandShelfChip(
                  item: item,
                  skin: skin,
                  zh: zh,
                  showLocalSend: hasLocalSend && item.isFile,
                  onOpen: () => _openItem(item),
                  onCopy: () => _copyItem(item),
                  onLocalSend: () => _shareViaLocalSend(item),
                  onRemove: () => store.removeById(item.id),
                  onStartOutboundDrag: () =>
                      unawaited(_startOutboundDrag(ref, item)),
                );
              },
            ),
          ),
          const SizedBox(width: 6),
          Pressable(
            onTap: store.clear,
            scale: Pressable.small,
            child: Container(
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 9),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: skin.plate,
                borderRadius: BorderRadius.circular(skin.corner(11, 34)),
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

class _IslandShelfChip extends StatefulWidget {
  const _IslandShelfChip({
    required this.item,
    required this.skin,
    required this.zh,
    required this.showLocalSend,
    required this.onOpen,
    required this.onCopy,
    required this.onLocalSend,
    required this.onRemove,
    required this.onStartOutboundDrag,
  });

  final IslandDropShelfItem item;
  final IslandSkin skin;
  final bool zh;
  final bool showLocalSend;
  final VoidCallback onOpen;
  final VoidCallback onCopy;
  final VoidCallback onLocalSend;
  final VoidCallback onRemove;
  final VoidCallback onStartOutboundDrag;

  @override
  State<_IslandShelfChip> createState() => _IslandShelfChipState();
}

class _IslandShelfChipState extends State<_IslandShelfChip> {
  int? _pointerId;
  Offset _downPos = Offset.zero;
  bool _dragging = false;

  ShellDragPayload _payloadFor(IslandDropShelfItem item) {
    if (item.isFile) {
      return ShellDragPayload(
        kind: ShellDragPayloadKind.file,
        id: item.path!,
        sourceSurfaceId: 'island.shelf',
        label: item.label,
        iconName: item.isDirectory ? 'folder' : (item.isImage ? 'photo' : 'doc'),
        extra: <String, Object?>{
          'paths': <String>[item.path!],
          if (item.isImage) 'thumbnailPath': item.path!,
          'count': 1,
        },
      );
    }
    return ShellDragPayload(
      kind: ShellDragPayloadKind.text,
      id: item.id,
      sourceSurfaceId: 'island.shelf',
      label: item.label,
      iconName: 'clipboard',
      extra: <String, Object?>{'text': item.text ?? item.label},
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final skin = widget.skin;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) {
        if (e.buttons != kPrimaryButton) return;
        _pointerId = e.pointer;
        _downPos = e.position;
        _dragging = false;
      },
      onPointerMove: (e) {
        if (_pointerId != e.pointer) return;
        if (!_dragging) {
          if ((e.position - _downPos).distance < 14.0) return;
          _dragging = true;
          KitHaptics.click();
          shellCrossSurfaceDragBus.beginDrag(
            _payloadFor(item),
            ShellDragPoint(e.position.dx, e.position.dy),
          );
          if (mounted) setState(() {});
          return;
        }
        shellCrossSurfaceDragBus.updatePointer(
          ShellDragPoint(e.position.dx, e.position.dy),
        );
      },
      onPointerUp: (e) {
        if (_pointerId != e.pointer) return;
        final wasDragging = _dragging;
        _pointerId = null;
        _dragging = false;
        if (wasDragging) {
          final hoveredAction = shellCrossSurfaceDragBus.hover?.action;
          final dropped = shellCrossSurfaceDragBus.endDrag(commit: true);
          if (dropped && hoveredAction == ShellDropAction.trash) {
            widget.onRemove();
          }
          if (mounted) setState(() {});
        }
      },
      onPointerCancel: (e) {
        if (_pointerId != e.pointer) return;
        final wasDragging = _dragging;
        _pointerId = null;
        _dragging = false;
        if (wasDragging) {
          shellCrossSurfaceDragBus.cancelDrag();
          if (mounted) setState(() {});
        }
      },
      child: Opacity(
        opacity: _dragging ? 0.45 : 1.0,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 212),
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
          decoration: BoxDecoration(
            color: skin.plate,
            borderRadius: BorderRadius.circular(skin.corner(11, 38)),
            border: skin.controlLine == null
                ? null
                : Border.all(color: skin.controlLine!),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Pressable(
                onTap: widget.onOpen,
                scale: Pressable.small,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (item.isImage)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: Image.file(
                            File(item.path!),
                            fit: BoxFit.cover,
                            cacheWidth: 72,
                            errorBuilder: (_, _, _) => Icon(
                              KitIcons.photo,
                              size: 13,
                              color: skin.accent,
                            ),
                          ),
                        ),
                      )
                    else
                      Icon(
                        item.isDirectory
                            ? KitIcons.folder
                            : item.isFile
                            ? KitIcons.doc
                            : KitIcons.clipboard,
                        size: 13.5,
                        color: skin.accent,
                      ),
                    const SizedBox(width: 6),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 88),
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
              Tooltip(
                message: widget.zh ? '拖入外部应用' : 'Drag to External App',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanStart: (_) => widget.onStartOutboundDrag(),
                  onTap: widget.onStartOutboundDrag,
                  child: Padding(
                    padding: const EdgeInsets.all(3),
                    child: Icon(
                      KitIcons.arrowUp,
                      size: 11.5,
                      color: skin.accent,
                    ),
                  ),
                ),
              ),
              if (widget.showLocalSend)
                Tooltip(
                  message: 'LocalSend',
                  child: Pressable(
                    onTap: widget.onLocalSend,
                    scale: Pressable.small,
                    child: Padding(
                      padding: const EdgeInsets.all(2.5),
                      child: Icon(
                        KitIcons.globe,
                        size: 11,
                        color: skin.dim,
                      ),
                    ),
                  ),
                ),
              Pressable(
                onTap: widget.onCopy,
                scale: Pressable.small,
                child: Padding(
                  padding: const EdgeInsets.all(2.5),
                  child: Icon(
                    KitIcons.clipboard,
                    size: 11,
                    color: skin.dim,
                  ),
                ),
              ),
              Pressable(
                onTap: widget.onRemove,
                scale: Pressable.small,
                child: Padding(
                  padding: const EdgeInsets.all(2.5),
                  child: Icon(
                    KitIcons.xmark,
                    size: 10.5,
                    color: skin.dim,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
