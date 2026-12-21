import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_flutter_sdk/wallpaper.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellDragPayload, ShellDragPayloadKind;
import 'package:denial_services/outbound_drag.dart' show ShellOutboundDrag;
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../surface/shell_drag_handle.dart' show ShellDragHandle;
import 'omni_launcher_models.dart';

Widget buildOmniEntryArtwork({
  required BuildContext context,
  required OmniLauncherEntry entry,
  required ShellServices services,
  required Color accent,
  required bool dark,
  double size = 28,
}) {
  if (entry.mode == OmniLauncherMode.apps && entry.appId != null) {
    return SizedBox(
      width: size,
      height: size,
      child: services.buildApplicationIcon(context, entry.appId!),
    );
  }
  if (entry.mode == OmniLauncherMode.wallpaper) {
    final candidate = entry.metadata['candidate'];
    if (candidate is WallpaperCandidate) {
      final provider = wallpaperCandidateImageProvider(
        candidate,
        cacheHeight: 96,
      );
      if (provider != null) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            width: size,
            height: size,
            child: Image(
              image: provider,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Icon(
                Icons.wallpaper_rounded,
                size: size * 0.7,
                color: accent,
              ),
            ),
          ),
        );
      }
    }
  }
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: accent.withValues(alpha: dark ? 0.18 : 0.12),
      borderRadius: BorderRadius.circular(7),
    ),
    alignment: Alignment.center,
    child: Icon(kitIconForName(entry.iconName), size: size * 0.56, color: accent),
  );
}

ShellDragPayload? payloadForOmniEntry(OmniLauncherEntry entry) {
  if (entry.supportsDockPin) {
    return ShellDragPayload(
      kind: ShellDragPayloadKind.launcherApp,
      id: entry.desktopId ?? entry.appId!,
      sourceSurfaceId: 'omni_launcher',
      label: entry.title,
      extra: <String, Object?>{'appId': entry.appId!},
    );
  }
  final path = entry.filePath?.trim();
  if (path != null && path.isNotEmpty) {
    final isImg = ShellOutboundDrag.isImagePath(path);
    final isDir = entry.iconName == 'folder';
    return ShellDragPayload(
      kind: ShellDragPayloadKind.file,
      id: path,
      sourceSurfaceId: 'omni_launcher',
      label: entry.title,
      iconName: isDir ? 'folder' : (isImg ? 'photo' : 'doc'),
      extra: <String, Object?>{
        'paths': <String>[path],
        'isDirectory': isDir,
        if (isImg) 'thumbnailPath': path,
        'count': 1,
      },
    );
  }
  if (entry.clipboardId != null) {
    final isImg = entry.iconName == 'photo' || entry.iconName == 'image';
    return ShellDragPayload(
      kind: isImg ? ShellDragPayloadKind.file : ShellDragPayloadKind.text,
      id: 'clipboard:${entry.clipboardId}',
      sourceSurfaceId: 'omni_launcher',
      label: entry.title,
      iconName: isImg ? 'photo' : 'clipboard',
      extra: <String, Object?>{
        'clipboardEntryId': entry.clipboardId,
        if (!isImg && entry.title.trim().isNotEmpty) 'text': entry.title,
      },
    );
  }
  if (entry.mode == OmniLauncherMode.calc && entry.title.trim().isNotEmpty) {
    return ShellDragPayload(
      kind: ShellDragPayloadKind.text,
      id: entry.id,
      sourceSurfaceId: 'omni_launcher',
      label: entry.title,
      iconName: 'clipboard',
      extra: <String, Object?>{'text': entry.title},
    );
  }
  return null;
}

Widget _wrapLauncherAppDrag({
  required OmniLauncherEntry entry,
  required Widget child,
}) {
  final payload = payloadForOmniEntry(entry);
  if (payload == null) return child;
  return ShellDragHandle(payloadBuilder: () => payload, child: child);
}

/// Spotlight / Bento list row for one [OmniLauncherEntry].
class OmniLauncherResultTile extends StatelessWidget {
  const OmniLauncherResultTile({
    required this.entry,
    required this.services,
    required this.selected,
    required this.onTap,
    required this.onHover,
    super.key,
  });

  final OmniLauncherEntry entry;
  final ShellServices services;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onHover;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final dark = theme.brightness == Brightness.dark;
    final ink = theme.colors.textPrimary;
    final muted = theme.colors.textSecondary;
    final radius = BorderRadius.circular(style.corner(10));

    final tile = MouseRegion(
      onEnter: (_) => onHover(),
      child: Pressable(
        onTap: onTap,
        scale: 0.99,
        semanticLabel: entry.subtitle.isEmpty
            ? entry.title
            : '${entry.title}, ${entry.subtitle}',
        semanticSelected: selected,
        shape: radius,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: selected
                ? accent.withValues(alpha: dark ? 0.22 : 0.14)
                : const Color(0x00000000),
            borderRadius: radius,
            border: Border.all(
              color: selected
                  ? accent.withValues(alpha: 0.45)
                  : const Color(0x00000000),
              width: 0.8,
            ),
          ),
          child: Row(
            children: <Widget>[
              buildOmniEntryArtwork(
                context: context,
                entry: entry,
                services: services,
                accent: accent,
                dark: dark,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      entry.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KitTypography.menuRow.copyWith(
                        fontSize: 13,
                        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                        color: ink,
                      ),
                    ),
                    if (entry.subtitle.isNotEmpty)
                      Text(
                        entry.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KitTypography.caption.copyWith(
                          fontSize: 11,
                          color: muted,
                        ),
                      ),
                  ],
                ),
              ),
              if (entry.badge.isNotEmpty) ...<Widget>[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? accent.withValues(alpha: 0.22)
                        : ink.withValues(alpha: 0.07),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    entry.badge,
                    style: KitTypography.caption.copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: selected ? accent : muted,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return _wrapLauncherAppDrag(entry: entry, child: tile);
  }
}

/// Grid card tile used by `OmniLauncherSkin.grid` (GNOME / Cutefish / Cosmic).
class OmniLauncherGridTile extends StatelessWidget {
  const OmniLauncherGridTile({
    required this.entry,
    required this.services,
    required this.selected,
    required this.onTap,
    required this.onHover,
    super.key,
  });

  final OmniLauncherEntry entry;
  final ShellServices services;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onHover;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final dark = theme.brightness == Brightness.dark;
    final ink = theme.colors.textPrimary;
    final radius = BorderRadius.circular(style.corner(12));

    final tile = MouseRegion(
      onEnter: (_) => onHover(),
      child: Pressable(
        onTap: onTap,
        scale: 0.96,
        shape: radius,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? accent.withValues(alpha: dark ? 0.22 : 0.14)
                : ink.withValues(alpha: dark ? 0.04 : 0.03),
            borderRadius: radius,
            border: Border.all(
              color: selected
                  ? accent.withValues(alpha: 0.50)
                  : ink.withValues(alpha: 0.07),
              width: selected ? 1.1 : 0.7,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              buildOmniEntryArtwork(
                context: context,
                entry: entry,
                services: services,
                accent: accent,
                dark: dark,
                size: 36,
              ),
              const SizedBox(height: 7),
              Text(
                entry.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: KitTypography.caption.copyWith(
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return _wrapLauncherAppDrag(entry: entry, child: tile);
  }
}

/// Horizontal mode filter chip strip with active count/highlight.
class OmniModeChipsBar extends StatelessWidget {
  const OmniModeChipsBar({
    required this.activeMode,
    required this.onSelect,
    super.key,
  });

  final OmniLauncherMode activeMode;
  final ValueChanged<OmniLauncherMode> onSelect;

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final onAccent = style.onAccent(theme);
    final ink = theme.colors.textPrimary;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: <Widget>[
          for (var i = 0; i < OmniLauncherMode.values.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: 5),
            _chip(
              mode: OmniLauncherMode.values[i],
              selected: OmniLauncherMode.values[i] == activeMode,
              zh: zh,
              accent: accent,
              onAccent: onAccent,
              ink: ink,
              radius: style.pill(14),
            ),
          ],
        ],
      ),
    );
  }

  Widget _chip({
    required OmniLauncherMode mode,
    required bool selected,
    required bool zh,
    required Color accent,
    required Color onAccent,
    required Color ink,
    required double radius,
  }) {
    final borderRadius = BorderRadius.circular(radius);
    return Pressable(
      onTap: () => onSelect(mode),
      scale: 0.96,
      shape: borderRadius,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? accent : ink.withValues(alpha: 0.06),
          borderRadius: borderRadius,
          border: Border.all(
            color: selected ? accent : ink.withValues(alpha: 0.08),
            width: 0.7,
          ),
        ),
        child: Text(
          mode.label(zh: zh),
          style: KitTypography.caption.copyWith(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: selected ? onAccent : ink.withValues(alpha: 0.8),
          ),
        ),
      ),
    );
  }
}
