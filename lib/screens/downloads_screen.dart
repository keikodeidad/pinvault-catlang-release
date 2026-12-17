import 'package:material_ui/material_ui.dart';

import '../core/app_scope.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/job_card.dart';

class DownloadsScreen extends StatelessWidget {
  const DownloadsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final theme = Theme.of(context);
    final active = app.activeJobs;
    final finished = app.finishedJobs;
    final totalBytes = app.jobs.values.fold<int>(0, (sum, job) => sum + job.bytes);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Descargas'),
        actions: [
          if (finished.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: TextButton.icon(
                onPressed: () => _confirmClear(context),
                icon: const Icon(Icons.cleaning_services_rounded, size: 17),
                label: const Text('Limpiar'),
              ),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          _SummaryCard(
            active: active.length,
            completed: app.completedFiles,
            failed: app.failedFiles,
            bytes: totalBytes,
            onCancelAll: active.isEmpty ? null : () => app.cancelAll(),
            onOpenGallery: () => app.openGallery(),
          ),
          const SizedBox(height: 20),
          if (active.isNotEmpty) ...[
            const SectionTitle(
              title: 'En curso',
              subtitle: 'Puedes cancelar cada descarga',
            ),
            for (final job in active) ...[
              JobCard(
                job: job,
                onCancel: () => app.cancelJob(job.id),
                onOpenGallery: () => app.openGallery(),
              ),
              const SizedBox(height: 10),
            ],
            const SizedBox(height: 10),
          ],
          if (finished.isNotEmpty) ...[
            const SectionTitle(
              title: 'Historial',
              subtitle: 'Descargas de esta sesión',
            ),
            for (final job in finished) ...[
              JobCard(
                job: job,
                onOpenGallery: () => app.openGallery(),
              ),
              const SizedBox(height: 10),
            ],
          ],
          if (active.isEmpty && finished.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 40),
              child: EmptyState(
                icon: Icons.download_for_offline_rounded,
                title: 'Sin descargas todavía',
                message:
                    'Abre Pinterest, YouTube o TikTok, pega un enlace y toca Analizar. La cola aparecerá aquí.',
              ),
            ),
          const SizedBox(height: 8),
          if (active.isEmpty && finished.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'Los archivos quedan en Pictures/${app.settings.folder}, Movies/${app.settings.folder} y Music/${app.settings.folder}.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _confirmClear(BuildContext context) async {
    final app = AppScope.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Limpiar historial'),
        content: const Text(
          'Se quitarán de la lista las descargas terminadas. Los archivos guardados en la galería no se borran.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Limpiar'),
          ),
        ],
      ),
    );
    if (ok == true) app.clearFinished();
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.active,
    required this.completed,
    required this.failed,
    required this.bytes,
    this.onCancelAll,
    required this.onOpenGallery,
  });

  final int active;
  final int completed;
  final int failed;
  final int bytes;
  final VoidCallback? onCancelAll;
  final VoidCallback onOpenGallery;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SurfaceCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: const BoxDecoration(
              gradient: PinGradients.hero,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        active > 0 ? 'Trabajando…' : 'Todo al día',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        active > 0
                            ? '$active ${active == 1 ? 'descarga activa' : 'descargas activas'}'
                            : 'Cada descarga lista para tu galería',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Icon(
                    active > 0
                        ? Icons.downloading_rounded
                        : Icons.cloud_done_rounded,
                    color: Colors.white,
                    size: 25,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    _MiniStat(
                      value: '$completed',
                      label: 'guardados',
                      color: PinColors.mint,
                    ),
                    _MiniStat(
                      value: formatBytes(bytes),
                      label: 'este sesión',
                      color: PinColors.violet,
                    ),
                    _MiniStat(
                      value: '$failed',
                      label: 'errores',
                      color: failed > 0
                          ? const Color(0xFFFF7A7A)
                          : PinColors.amber,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: onOpenGallery,
                        icon: const Icon(Icons.photo_library_rounded, size: 18),
                        label: const Text('Abrir galería'),
                      ),
                    ),
                    if (onCancelAll != null) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: onCancelAll,
                          icon: const Icon(Icons.stop_circle_rounded, size: 18),
                          label: const Text('Cancelar todo'),
                        ),
                      ),
                    ],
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

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.value,
    required this.label,
    required this.color,
  });

  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(label, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}
