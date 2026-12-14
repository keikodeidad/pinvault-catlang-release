import 'package:material_ui/material_ui.dart';

import '../core/app_scope.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/job_card.dart';
import '../widgets/link_analyzer.dart';
import '../widgets/preview_card.dart';
import 'preview_page.dart';
import 'tiktok_screen.dart';
import 'youtube_screen.dart';

class PinterestScreen extends StatefulWidget {
  const PinterestScreen({super.key});

  @override
  State<PinterestScreen> createState() => _PinterestScreenState();
}

class _PinterestScreenState extends State<PinterestScreen> {
  final controller = TextEditingController();
  final analyzerKey = GlobalKey<LinkAnalyzerCardState>();
  bool starting = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = AppScope.of(context);
    final pending = app.takePendingUrl();
    if (pending != null && pending.trim().isNotEmpty) {
      controller.text = extractUrl(pending);
      controller.selection = TextSelection.collapsed(
        offset: controller.text.length,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) analyzerKey.currentState?.analyze();
      });
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> _download(PreviewModel preview) async {
    final app = AppScope.of(context);
    if (starting) return;
    setState(() => starting = true);
    final id = await app.startDownload(target: preview);
    if (!mounted) return;
    setState(() => starting = false);
    if (id != null) {
      showPinSnack(context, 'Descarga añadida a la cola');
    } else if (app.error != null) {
      showPinSnack(context, app.error!, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final theme = Theme.of(context);
    final preview = app.preview;
    final recent = app.jobs.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final latest = recent.take(2).toList(growable: false);

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () async => app.refreshEngineStatus(),
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            _Hero(
              completed: app.completedFiles,
              failed: app.failedFiles,
              active: app.activeJobs.length,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LinkAnalyzerCard(
                    key: analyzerKey,
                    controller: controller,
                    onAnalyzed: (value) {},
                  ),
                  const SizedBox(height: 16),
                  if (app.analyzing) const _AnalyzingCard(),
                  if (preview != null && !app.analyzing) ...[
                    PreviewCard(
                      preview: preview,
                      busy: starting,
                      onDownload: () => _download(preview),
                      onOpen: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => PreviewPage(preview: preview),
                        ),
                      ),
                      onSelect: preview.isBoard
                          ? () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => PreviewPage(preview: preview),
                              ),
                            ).then((_) {
                              // La PreviewPage maneja su propio estado de selección
                            })
                          : null,
                    ),
                  ],
                  if (app.error != null && preview == null && !app.analyzing)
                    _ErrorCard(message: app.error!),
                  if (preview == null && app.error == null && !app.analyzing)
                    const _HowItWorks(),
                  if (latest.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    SectionTitle(
                      title: 'Actividad reciente',
                      subtitle: 'Últimas descargas de este dispositivo',
                      trailing: TextButton(
                        onPressed: () => app.setTab(2),
                        child: const Text('Ver todo'),
                      ),
                    ),
                    for (final job in latest) ...[
                      JobCard(
                        job: job,
                        onCancel: () => app.cancelJob(job.id),
                        onOpenGallery: () => app.openGallery(),
                      ),
                      const SizedBox(height: 10),
                    ],
                  ],
                  const SizedBox(height: 22),
                  SectionTitle(
                    title: 'Redes',
                    subtitle: 'Cada red tiene su propia ventana',
                    trailing: TextButton(
                      onPressed: () => app.setTab(1),
                      child: const Text('Abrir'),
                    ),
                  ),
                  _NetworkStrip(onOpen: (network) {
                    if (network == 'youtube') {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const YoutubeScreen(),
                        ),
                      );
                    } else if (network == 'tiktok') {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const TikTokScreen(),
                        ),
                      );
                    } else {
                      app.setTab(1);
                    }
                  }),
                  const SizedBox(height: 24),
                  SurfaceCard(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: PinColors.mint.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.folder_special_rounded,
                            color: PinColors.mint,
                            size: 21,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Se guarda en ${app.settings.folder}',
                                style: theme.textTheme.titleMedium,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Imágenes en Pictures · videos en Movies',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({
    required this.completed,
    required this.failed,
    required this.active,
  });

  final int completed;
  final int failed;
  final int active;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final titleColor = isDark ? Colors.white : const Color(0xFF21121A);
    final subtitleColor =
        isDark ? Colors.white70 : const Color(0xFF7A687F);
    return Container(
      decoration: BoxDecoration(
        gradient: isDark ? PinGradients.hero : PinGradients.heroLight,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(30)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const PinLogo(size: 46),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Pinvault',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              color: titleColor,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            '+',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              color: isDark
                                  ? PinColors.accent
                                  : PinColors.accentDeep,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        'Guarda Pinterest sin perder calidad',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: subtitleColor,
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  _EngineDot(active: active > 0, isDark: isDark),
                ],
              ),
              const SizedBox(height: 22),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _Stat(
                    value: '$completed',
                    label: 'archivos',
                    icon: Icons.download_done_rounded,
                    isDark: isDark,
                  ),
                  _Stat(
                    value: '$active',
                    label: 'en curso',
                    icon: Icons.bolt_rounded,
                    isDark: isDark,
                  ),
                  if (failed > 0)
                    _Stat(
                      value: '$failed',
                      label: 'con error',
                      icon: Icons.error_outline_rounded,
                      isDark: isDark,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.value,
    required this.label,
    required this.icon,
    required this.isDark,
  });

  final String value;
  final String label;
  final IconData icon;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final fg = isDark ? Colors.white : const Color(0xFF21121A);
    final soft = isDark ? Colors.white70 : const Color(0xFF6E5A74);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.08)
            : Colors.white.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.12)
              : const Color(0xFFE7D6DF),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: soft),
          const SizedBox(width: 7),
          Text(
            value,
            style: TextStyle(
              color: fg,
              fontWeight: FontWeight.w800,
              fontSize: 14,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(color: soft, fontSize: 11.5),
          ),
        ],
      ),
    );
  }
}

class _EngineDot extends StatelessWidget {
  const _EngineDot({required this.active, required this.isDark});

  final bool active;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final color = active ? PinColors.accent : PinColors.mint;
    final fg = isDark ? Colors.white70 : const Color(0xFF6E5A74);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.08)
            : Colors.white.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.14)
              : const Color(0xFFE7D6DF),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            active ? 'Descargando' : 'Listo',
            style: TextStyle(
              color: fg,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _AnalyzingCard extends StatelessWidget {
  const _AnalyzingCard();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Leyendo Pinterest…',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            height: 10,
            decoration: BoxDecoration(
              color: scheme.outline.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (var i = 0; i < 4; i++) ...[
                Expanded(
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: Container(
                      decoration: BoxDecoration(
                        color: scheme.outline.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
                if (i < 3) const SizedBox(width: 10),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SurfaceCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: scheme.error.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              Icons.link_off_rounded,
              color: scheme.error,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('No pude abrir el enlace', style: theme.textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(
                  message,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HowItWorks extends StatelessWidget {
  const _HowItWorks();

  @override
  Widget build(BuildContext context) {
    final items = const [
      (
        Icons.link_rounded,
        'Pega un enlace público',
        'Pines, videos, GIFs, tableros y secciones de Pinterest.',
      ),
      (
        Icons.image_rounded,
        'El original, sin recortes',
        'Usamos la imagen de mayor resolución y el video en su mejor calidad.',
      ),
      (
        Icons.photo_library_rounded,
        'Directo a tu galería',
        'Cada tablero se guarda en su propia subcarpeta.',
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 4),
        const SectionTitle(
          title: 'Cómo funciona',
          subtitle: 'Sin cuenta, solo contenido público',
        ),
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SurfaceCard(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: PinColors.accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: PinColors.accent.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Icon(item.$1, color: PinColors.accent, size: 19),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.$2,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.$3,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _NetworkStrip extends StatelessWidget {
  const _NetworkStrip({required this.onOpen});

  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    const networks = [
      ('pinterest', 'Pinterest', PinColors.accent, Icons.push_pin_rounded),
      ('tiktok', 'TikTok', Color(0xFF25F4EE), Icons.music_note_rounded),
      ('x', 'X', Color(0xFFB0B0B0), Icons.alternate_email_rounded),
      ('youtube', 'YouTube', Color(0xFFFF5252), Icons.play_circle_fill_rounded),
    ];
    return Row(
      children: [
        for (final network in networks) ...[
          Expanded(
            child: InkWell(
              onTap: () => onOpen(network.$1),
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Theme.of(context)
                        .colorScheme
                        .outline
                        .withValues(alpha: 0.55),
                  ),
                ),
                child: Column(
                  children: [
                    Icon(network.$4, color: network.$3, size: 22),
                    const SizedBox(height: 6),
                    Text(
                      network.$2,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (network.$1 != 'youtube') const SizedBox(width: 8),
        ],
      ],
    );
  }
}
