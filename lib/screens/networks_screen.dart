import 'package:material_ui/material_ui.dart';

import '../core/app_scope.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import 'tiktok_screen.dart';
import 'youtube_screen.dart';

class NetworksScreen extends StatelessWidget {
  const NetworksScreen({super.key});

  static const _networks = [
    _NetworkInfo(
      id: 'pinterest',
      name: 'Pinterest',
      handle: 'Pines, tableros y secciones',
      description:
          'El MVP completo: imágenes originales, GIFs y videos HLS con yt-dlp.',
      icon: Icons.push_pin_rounded,
      gradient: PinGradients.networkPinterest,
      ready: true,
      features: ['Pin individual', 'Tablero completo', 'Secciones', 'Videos'],
    ),
    _NetworkInfo(
      id: 'tiktok',
      name: 'TikTok',
      handle: 'Videos sin marca de agua',
      description:
          'Descarga videos sin marca de agua con audio original usando yt-dlp.',
      icon: Icons.music_note_rounded,
      gradient: PinGradients.networkTikTok,
      ready: true,
      features: ['Video HD', 'Audio', 'Sin marca de agua', 'MP3'],
    ),
    _NetworkInfo(
      id: 'x',
      name: 'X / Twitter',
      handle: 'Videos y galerías',
      description:
          'Hilos, videos y todas las imágenes de un tweet público en una sola cola.',
      icon: Icons.alternate_email_rounded,
      gradient: PinGradients.networkX,
      ready: false,
      features: ['Video', 'Galería', 'Hilos', 'GIF'],
    ),
    _NetworkInfo(
      id: 'youtube',
      name: 'YouTube',
      handle: 'Video y audio',
      description:
          'Todas las resoluciones hasta 4K, Shorts y audio original o MP3 con FFmpeg.',
      icon: Icons.play_circle_fill_rounded,
      gradient: PinGradients.networkYoutube,
      ready: true,
      features: ['4K', 'Audio MP3', 'Shorts', 'Todas las calidades'],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final app = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Redes'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: NetworkBadge(
                label: '3 activas',
                icon: Icons.bolt_rounded,
                color: PinColors.mint,
                compact: true,
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          Text(
            'Cada red abre su propia ventana con su analizador, vista previa y cola.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          for (final network in _networks) ...[
            _NetworkCard(
              info: network,
              onOpen: () {
                if (network.id == 'youtube') {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const YoutubeScreen(),
                    ),
                  );
                } else if (network.id == 'tiktok') {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const TikTokScreen(),
                    ),
                  );
                } else if (network.ready) {
                  app.setTab(0);
                } else {
                  _showSoon(context, network);
                }
              },
            ),
            const SizedBox(height: 12),
          ],
          const SizedBox(height: 8),
          SurfaceCard(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.tips_and_updates_rounded,
                  color: PinColors.amber,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Una sola cola, todas las redes',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Las descargas de cualquier red comparten administrador de archivos, carpeta y ajustes de calidad.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showSoon(BuildContext context, _NetworkInfo info) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) {
        final theme = Theme.of(context);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        gradient: info.gradient,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(info.icon, color: Colors.white, size: 23),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(info.name, style: theme.textTheme.titleLarge),
                          Text(info.handle, style: theme.textTheme.bodySmall),
                        ],
                      ),
                    ),
                    NetworkBadge(
                      label: 'Próximamente',
                      icon: Icons.schedule_rounded,
                      color: PinColors.amber,
                      compact: true,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(info.description, style: theme.textTheme.bodyMedium),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final feature in info.features)
                      Pill(text: feature, icon: Icons.check_rounded),
                  ],
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.construction_rounded,
                        size: 18,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'El motor yt-dlp y la cola ya están listos. Falta el extractor específico de esta red.',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('Entendido'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _NetworkCard extends StatelessWidget {
  const _NetworkCard({required this.info, required this.onOpen});

  final _NetworkInfo info;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SurfaceCard(
      padding: EdgeInsets.zero,
      onTap: onOpen,
      child: Column(
        children: [
          Container(
            height: 92,
            decoration: BoxDecoration(
              gradient: info.gradient,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Icon(info.icon, color: Colors.white, size: 26),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          info.name,
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          info.handle,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          info.ready
                              ? Icons.check_circle_rounded
                              : Icons.lock_clock_rounded,
                          size: 13,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          info.ready ? 'Activa' : 'Pronto',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    info.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.arrow_forward_rounded,
                  size: 18,
                  color: info.ready ? scheme.primary : scheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NetworkInfo {
  const _NetworkInfo({
    required this.id,
    required this.name,
    required this.handle,
    required this.description,
    required this.icon,
    required this.gradient,
    required this.ready,
    required this.features,
  });

  final String id;
  final String name;
  final String handle;
  final String description;
  final IconData icon;
  final Gradient gradient;
  final bool ready;
  final List<String> features;
}
