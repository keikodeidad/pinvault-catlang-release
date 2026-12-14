import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../core/format.dart';
import '../core/models.dart';
import '../core/theme.dart';
import 'common.dart';

class PreviewCard extends StatelessWidget {
  const PreviewCard({
    super.key,
    required this.preview,
    required this.onDownload,
    this.onOpen,
    this.onSelect,
    this.busy = false,
    this.compact = false,
  });

  final PreviewModel preview;
  final VoidCallback onDownload;
  final VoidCallback? onOpen;
  final VoidCallback? onSelect;
  final bool busy;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final thumbs = preview.items
        .where((item) => (item.thumbnail ?? '').isNotEmpty)
        .take(compact ? 4 : 6)
        .toList(growable: false);

    return SurfaceCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              AspectRatio(
                aspectRatio: compact ? 16 / 9 : 4 / 3,
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                  child: ThumbImage(
                    url: preview.cover ?? (thumbs.isNotEmpty ? thumbs.first.thumbnail : null),
                    icon: preview.isBoard
                        ? Icons.dashboard_customize_rounded
                        : Icons.push_pin_rounded,
                  ),
                ),
              ),
              Positioned(
                left: 12,
                top: 12,
                child: NetworkBadge(
                  label: networkLabel(preview.network),
                  icon: Icons.push_pin_rounded,
                  color: PinColors.accent,
                ),
              ),
              Positioned(
                right: 12,
                top: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    kindLabel(preview.kind),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              if (onOpen != null)
                Positioned.fill(
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: onOpen,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                    ),
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  preview.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge,
                ),
                if ((preview.subtitle ?? '').isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    preview.subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Pill(
                      text: preview.isBoard
                          ? '${preview.total} pines'
                          : '${preview.mediaCount} archivos',
                      icon: preview.isBoard
                          ? Icons.grid_view_rounded
                          : Icons.photo_library_rounded,
                      color: scheme.primary,
                    ),
                    if (preview.isBoard)
                      Pill(
                        text: '${preview.itemCount} en vista previa',
                        icon: Icons.visibility_rounded,
                      ),
                    if (preview.boardName != null && !preview.isBoard)
                      Pill(
                        text: preview.boardName!,
                        icon: Icons.dashboard_rounded,
                      ),
                  ],
                ),
                if (thumbs.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 54,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: thumbs.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final item = thumbs[index];
                        return ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: SizedBox(
                            width: 54,
                            height: 54,
                            child: ThumbImage(
                              url: item.thumbnail,
                              icon: item.isVideo
                                  ? Icons.play_circle_fill_rounded
                                  : Icons.image_rounded,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: busy ? null : onDownload,
                        icon: busy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.download_rounded, size: 20),
                        label: Text(
                          busy
                              ? 'Enviando…'
                              : preview.isBoard
                                  ? 'Descargar tablero'
                                  : 'Descargar',
                        ),
                      ),
                    ),
                    if (preview.isBoard && onSelect != null) ...[
                      const SizedBox(width: 10),
                      SizedBox(
                        height: 54,
                        width: 54,
                        child: OutlinedButton(
                          onPressed: busy ? null : onSelect,
                          style: OutlinedButton.styleFrom(
                            padding: EdgeInsets.zero,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                          ),
                          child: const Icon(Icons.checklist_rounded, size: 20),
                        ),
                      ),
                    ],
                    if (onOpen != null) ...[
                      const SizedBox(width: 10),
                      SizedBox(
                        height: 54,
                        width: 54,
                        child: OutlinedButton(
                          onPressed: onOpen,
                          style: OutlinedButton.styleFrom(
                            padding: EdgeInsets.zero,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                          ),
                          child: const Icon(Icons.open_in_full_rounded, size: 20),
                        ),
                      ),
                    ],
                    const SizedBox(width: 10),
                    SizedBox(
                      height: 54,
                      width: 54,
                      child: OutlinedButton(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: preview.url));
                          showPinSnack(context, 'Enlace copiado');
                        },
                        style: OutlinedButton.styleFrom(
                          padding: EdgeInsets.zero,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                        child: const Icon(Icons.content_copy_rounded, size: 20),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
