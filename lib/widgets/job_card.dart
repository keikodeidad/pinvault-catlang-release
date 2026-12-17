import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/models.dart';
import '../core/theme.dart';
import 'common.dart';

class JobCard extends StatelessWidget {
  const JobCard({
    super.key,
    required this.job,
    this.onCancel,
    this.onOpenGallery,
  });

  final JobModel job;
  final VoidCallback? onCancel;
  final VoidCallback? onOpenGallery;

  Color get _statusColor {
    switch (job.status) {
      case 'completed':
        return PinColors.mint;
      case 'failed':
        return const Color(0xFFFF7A7A);
      case 'cancelled':
        return PinColors.amber;
      default:
        return PinColors.accent;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = _statusColor;
    final isActive = job.isActive;
    final showIndeterminate =
        isActive && job.total == 0 && job.status == 'resolving';
    final isAudio = job.isAudio;
    final iconGradient = job.isBoard
        ? PinGradients.violet
        : job.isYouTube
            ? PinGradients.networkYoutube
            : job.isTikTok
                ? PinGradients.networkTikTok
                : PinGradients.accent;
    final icon = job.isYouTube || job.isTikTok
        ? (isAudio ? Icons.music_note_rounded : Icons.play_arrow_rounded)
        : job.isBoard
            ? Icons.dashboard_customize_rounded
            : Icons.push_pin_rounded;

    return SurfaceCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  gradient: iconGradient,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  icon,
                  color: Colors.white,
                  size: 21,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      job.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Text(
                          kindLabel(job.kind),
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(width: 8),
                        Container(
                          width: 3,
                          height: 3,
                          decoration: BoxDecoration(
                            color: scheme.onSurfaceVariant,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          formatClock(job.createdAt),
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: color.withValues(alpha: 0.3)),
                ),
                child: Text(
                  job.statusLabel,
                  style: TextStyle(
                    color: color,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (isActive) ...[
                const SizedBox(width: 4),
                IconButton(
                  onPressed: onCancel,
                  tooltip: 'Cancelar',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: showIndeterminate ? null : job.progress,
              minHeight: 6,
              backgroundColor: scheme.outline.withValues(alpha: 0.25),
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                '${job.completed}${job.total > 0 ? ' / ${job.total}' : ''} archivos',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (job.failed > 0) ...[
                const SizedBox(width: 10),
                Text(
                  '${job.failed} con error',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: const Color(0xFFFF8A8A),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const Spacer(),
              if (job.bytes > 0)
                Text(formatBytes(job.bytes), style: theme.textTheme.bodySmall),
            ],
          ),
          if (isActive && job.current != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  Icons.downloading_rounded,
                  size: 13,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    job.current!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                if (job.currentProgress > 0 && job.currentProgress < 1)
                  Text(
                    '${(job.currentProgress * 100).round()}%',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
          ],
          if (job.error != null && job.status != 'completed') ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.error_outline_rounded, size: 14, color: scheme.error),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    job.error!,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
                  ),
                ),
              ],
            ),
          ],
          if (job.isDone) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(
                  Icons.folder_rounded,
                  size: 14,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    job.folder ?? 'Pinvault+',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                if (job.completed > 0)
                  TextButton.icon(
                    onPressed: onOpenGallery,
                    icon: const Icon(Icons.photo_library_rounded, size: 16),
                    label: const Text('Galería'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
