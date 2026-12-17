import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../core/app_scope.dart';
import '../core/app_state.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../core/pinvault_core.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/job_card.dart';

class TikTokScreen extends StatefulWidget {
  const TikTokScreen({super.key});

  @override
  State<TikTokScreen> createState() => _TikTokScreenState();
}

class _TikTokScreenState extends State<TikTokScreen> {
  static const _mp3Bitrates = [320, 256, 192, 128, 96];

  final controller = TextEditingController();

  YouTubeVideoModel? video;
  bool loading = false;
  bool starting = false;
  String? error;
  String mode = 'video';
  int? selectedHeight;
  String audioFormatId = 'best';
  int mp3Bitrate = 0;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.trim().isEmpty) return;
    final url = extractUrl(text);
    controller.text = url;
    controller.selection = TextSelection.collapsed(offset: url.length);
  }

  Future<void> _analyze() async {
    if (loading) return;
    final url = extractUrl(controller.text);
    if (url.trim().isEmpty) {
      setState(() => error = 'Pega un enlace de TikTok primero.');
      return;
    }
    if (detectNetwork(url) != 'tiktok' &&
        !RegExp(r'^\d{15,25}$').hasMatch(url)) {
      setState(() => error = 'Ese enlace no es de TikTok.');
      return;
    }
    FocusScope.of(context).unfocus();
    final app = AppScope.of(context);
    setState(() {
      loading = true;
      error = null;
      video = null;
    });
    try {
      final result = await app.resolveTikTok(url);
      if (!mounted) return;
      final height = _defaultHeight(result);
      setState(() {
        video = result;
        selectedHeight = height;
        audioFormatId = 'best';
        mp3Bitrate = 0;
        mode = result.videoQualities.isEmpty ? 'audio' : 'video';
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = readableError(e);
      });
    }
  }

  int? _defaultHeight(YouTubeVideoModel value) {
    if (value.videoQualities.isEmpty) return null;
    for (final quality in value.videoQualities) {
      if (quality.height == 1080) return quality.height;
      if (quality.height == 720) return quality.height;
    }
    return value.videoQualities.first.height;
  }

  YouTubeQualityModel? get _selectedVideo {
    final value = video;
    if (value == null || value.videoQualities.isEmpty) return null;
    for (final quality in value.videoQualities) {
      if (quality.height == selectedHeight) return quality;
    }
    return value.videoQualities.first;
  }

  List<_AudioChoice> _audioChoices(YouTubeVideoModel value) {
    return [
      const _AudioChoice(
        id: 'best',
        bitrate: 0,
        label: 'Mejor original',
        detail: 'Conserva la pista original sin recodificar',
      ),
      for (final audio in value.audioQualities)
        _AudioChoice(
          id: audio.formatId,
          bitrate: 0,
          label: audio.label,
          detail: audio.bytes > 0 ? formatBytes(audio.bytes) : 'Pista original',
        ),
      for (final bitrate in _mp3Bitrates)
        _AudioChoice(
          id: null,
          bitrate: bitrate,
          label: 'MP3 · $bitrate kbps',
          detail: 'Convertido con FFmpeg',
        ),
    ];
  }

  int _audioIndex(List<_AudioChoice> choices) {
    if (mp3Bitrate > 0) {
      final mp3Index = _mp3Bitrates.indexOf(mp3Bitrate);
      if (mp3Index >= 0) {
        return 1 + (video?.audioQualities.length ?? 0) + mp3Index;
      }
    }
    final list = video?.audioQualities ?? const <YouTubeAudioModel>[];
    final originalIndex =
        list.indexWhere((audio) => audio.formatId == audioFormatId);
    if (originalIndex >= 0) return originalIndex + 1;
    return 0;
  }

  Future<void> _download() async {
    final value = video;
    if (value == null || starting) return;
    final app = AppScope.of(context);
    final quality = _selectedVideo;
    setState(() => starting = true);
    final id = await app.startTikTokDownload(
      url: value.url,
      mode: mode,
      height: mode == 'video' ? (quality?.height ?? 0) : 0,
      formatId: mode == 'video' ? quality?.formatId : null,
      audioFormatId:
          mode == 'audio' && mp3Bitrate == 0 ? audioFormatId : null,
      mp3Bitrate: mode == 'audio' ? mp3Bitrate : 0,
    );
    if (!mounted) return;
    setState(() => starting = false);
    if (id != null) {
      showPinSnack(
        context,
        mode == 'audio'
            ? 'Audio añadido a la cola'
            : 'Video añadido a la cola',
      );
    } else if (app.error != null) {
      showPinSnack(context, app.error!, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final theme = Theme.of(context);
    final value = video;
    final recent = app.jobs.values.where((job) => job.network == 'tiktok').toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                gradient: PinGradients.networkTikTok,
                borderRadius: BorderRadius.circular(9),
              ),
              child: const Icon(
                Icons.music_note_rounded,
                color: Colors.white,
                size: 21,
              ),
            ),
            const SizedBox(width: 9),
            const Text('TikTok'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Ver descargas',
            onPressed: () {
              Navigator.of(context).maybePop();
              app.setTab(2);
            },
            icon: Badge(
              isLabelVisible: app.activeJobs.isNotEmpty,
              label: Text('${app.activeJobs.length}'),
              child: const Icon(Icons.download_rounded),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          Text(
            'Descarga videos de TikTok sin marca de agua, con audio original.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          _linkCard(theme, app),
          if (loading) ...[
            const SizedBox(height: 16),
            const _LoadingCard(),
          ],
          if (error != null && !loading) ...[
            const SizedBox(height: 16),
            _ErrorCard(
              message: error!,
              showRetry: _isBotDetectionError(error!),
              onRetry: _analyze,
            ),
          ],
          if (value != null && !loading) ...[
            const SizedBox(height: 16),
            _videoCard(theme, value),
          ],
          if (recent.isNotEmpty) ...[
            const SizedBox(height: 22),
            SectionTitle(
              title: 'Cola de TikTok',
              subtitle: 'Video y audio de esta sesión',
              trailing: TextButton(
                onPressed: () {
                  Navigator.of(context).maybePop();
                  app.setTab(2);
                },
                child: const Text('Ver todo'),
              ),
            ),
            for (final job in recent.take(3)) ...[
              JobCard(
                job: job,
                onCancel: () => app.cancelJob(job.id),
                onOpenGallery: () => app.openGallery(),
              ),
              const SizedBox(height: 10),
            ],
          ],
          if (value == null && !loading && error == null) ...[
            const SizedBox(height: 18),
            const _HowItWorks(),
          ],
        ],
      ),
    );
  }

  Widget _linkCard(ThemeData theme, AppState app) {
    return SurfaceCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.link_rounded, color: theme.colorScheme.primary, size: 20),
              const SizedBox(width: 8),
              Text('Pega el enlace', style: theme.textTheme.titleMedium),
              const Spacer(),
              const NetworkBadge(
                label: 'TikTok',
                icon: Icons.music_note_rounded,
                color: Color(0xFF25F4EE),
                compact: true,
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: controller,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.go,
            autocorrect: false,
            enableSuggestions: false,
            onSubmitted: (_) => _analyze(),
            decoration: InputDecoration(
              hintText: 'tiktok.com/@user/video/... o vm.tiktok.com/...',
              prefixIcon: const Icon(Icons.public_rounded, size: 20),
              suffixIcon: IconButton(
                onPressed: _paste,
                tooltip: 'Pegar',
                icon: const Icon(Icons.content_paste_rounded, size: 20),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: loading ? null : _analyze,
              icon: loading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.auto_awesome_rounded, size: 20),
              label: Text(loading ? 'Analizando…' : 'Analizar video'),
            ),
          ),
          if (!loading) ...[
            const SizedBox(height: 10),
            Text(
              'Acepta videos normales, URLs cortas (vm.tiktok.com) y sin marca de agua.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }

  Widget _videoCard(ThemeData theme, YouTubeVideoModel value) {
    final choices = _audioChoices(value);
    final audioIndex = _audioIndex(choices);
    final safeAudioIndex =
        audioIndex < 0 || audioIndex >= choices.length ? 0 : audioIndex;
    final audioChoice = choices[safeAudioIndex];
    final quality = _selectedVideo;
    final scheme = theme.colorScheme;
    final maxQuality = value.videoQualities.isEmpty
        ? null
        : value.videoQualities.first.tag;

    return SurfaceCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: ClipRRect(
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(24)),
                  child: ThumbImage(
                    url: value.thumbnail,
                    icon: Icons.play_circle_fill_rounded,
                  ),
                ),
              ),
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Color(0x99000000)],
                      stops: [0.45, 1],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 12,
                top: 12,
                child: NetworkBadge(
                  label: 'TikTok',
                  icon: Icons.music_note_rounded,
                  color: const Color(0xFF25F4EE),
                ),
              ),
              if (value.duration > 0)
                Positioned(
                  right: 12,
                  bottom: 12,
                  child: _OverlayTag(text: formatDuration(value.duration)),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value.title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge,
                ),
                if ((value.author ?? '').isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(value.author!, style: theme.textTheme.bodySmall),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (value.duration > 0)
                      Pill(
                        text: formatDuration(value.duration),
                        icon: Icons.schedule_rounded,
                      ),
                    if (maxQuality != null)
                      Pill(
                        text: 'Hasta $maxQuality',
                        icon: Icons.high_quality_rounded,
                        color: scheme.primary,
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    for (final option in const [
                      ('video', 'Video', Icons.movie_rounded),
                      ('audio', 'Audio', Icons.music_note_rounded),
                    ]) ...[
                      ChoiceChip(
                        label: Text(option.$2),
                        avatar: Icon(option.$3, size: 16),
                        selected: mode == option.$1,
                        onSelected: (_) => setState(() => mode = option.$1),
                      ),
                      if (option.$1 == 'video') const SizedBox(width: 8),
                    ],
                  ],
                ),
                if (mode == 'video') ...[
                  const SizedBox(height: 16),
                  Text('Calidad de video', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  if (value.videoQualities.isEmpty)
                    Text(
                      'TikTok no publicó formatos de video para este enlace.',
                      style: theme.textTheme.bodySmall,
                    )
                  else ...[
                    _DropdownBox(
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          value: selectedHeight ??
                              value.videoQualities.first.height,
                          isExpanded: true,
                          items: [
                            for (final item in value.videoQualities)
                              DropdownMenuItem<int>(
                                value: item.height,
                                child: Text(item.label),
                              ),
                          ],
                          onChanged: (next) =>
                              setState(() => selectedHeight = next),
                        ),
                      ),
                    ),
                    if (quality != null) ...[
                      const SizedBox(height: 7),
                      Text(
                        [
                          quality.ext.toUpperCase(),
                          if (quality.bytes > 0) formatBytes(quality.bytes),
                          if (quality.muxed) 'audio incluido',
                        ].join(' · '),
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ],
                ],
                if (mode == 'audio') ...[
                  const SizedBox(height: 16),
                  Text('Calidad de audio', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  _DropdownBox(
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<int>(
                        value: safeAudioIndex,
                        isExpanded: true,
                        items: [
                          for (var i = 0; i < choices.length; i++)
                            DropdownMenuItem<int>(
                              value: i,
                              child: Text(choices[i].label),
                            ),
                        ],
                        onChanged: (next) {
                          if (next == null) return;
                          final choice = choices[next];
                          setState(() {
                            audioFormatId = choice.id ?? 'best';
                            mp3Bitrate = choice.bitrate;
                          });
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    audioChoice.detail,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest.withValues(alpha: 0.32),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        mode == 'audio'
                            ? Icons.library_music_rounded
                            : Icons.movie_rounded,
                        size: 17,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          mode == 'audio'
                              ? 'Se guarda en Music/${AppScope.of(context).settings.folder}'
                              : 'Se guarda en Movies/${AppScope.of(context).settings.folder}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: starting ? null : _download,
                    icon: starting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            mode == 'audio'
                                ? Icons.audio_file_rounded
                                : Icons.download_rounded,
                            size: 20,
                          ),
                    label: Text(
                      starting
                          ? 'Enviando…'
                          : mode == 'audio'
                              ? 'Descargar audio'
                              : 'Descargar video',
                    ),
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

class _DropdownBox extends StatelessWidget {
  const _DropdownBox({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.38),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outline.withValues(alpha: 0.6)),
      ),
      child: child,
    );
  }
}

class _OverlayTag extends StatelessWidget {
  const _OverlayTag({required this.text, Color? color}) : color = color ?? Colors.black;

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _LoadingCard extends StatelessWidget {
  const _LoadingCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SurfaceCard(
      child: Row(
        children: [
          SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Leyendo TikTok…', style: theme.textTheme.titleMedium),
                const SizedBox(height: 3),
                Text(
                  'yt-dlp está consultando título, duración, formatos y pistas de audio.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message, this.onRetry, this.showRetry = false});

  final String message;
  final VoidCallback? onRetry;
  final bool showRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: scheme.error.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(Icons.link_off_rounded, color: scheme.error, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('No pude abrir el video', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(message, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
          if (showRetry && onRetry != null) ...[
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(Icons.info_outline_rounded, size: 16, color: scheme.onSurfaceVariant),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'TikTok está bloqueando esta conexión. Puedes reintentar en unos minutos.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Reintentar'),
            ),
          ],
        ],
      ),
    );
  }
}

class _HowItWorks extends StatelessWidget {
  const _HowItWorks();

  @override
  Widget build(BuildContext context) {
    const items = [
      (
        Icons.link_rounded,
        'Pega un video de TikTok',
        'Acepta tiktok.com, vm.tiktok.com, vt.tiktok.com y IDs numéricos.',
      ),
      (
        Icons.high_quality_rounded,
        'Sin marca de agua',
        'Descarga el video original sin el logo de TikTok.',
      ),
      (
        Icons.audio_file_rounded,
        'Video o solo audio',
        'Elige la pista original (M4A) o convierte a MP3 con FFmpeg.',
      ),
      (
        Icons.folder_special_rounded,
        'Directo a tu galería',
        'Video en Movies/Pinvault+ y audio en Music/Pinvault+.',
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
                      color: const Color(0xFF25F4EE).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: const Color(0xFF25F4EE).withValues(alpha: 0.28),
                      ),
                    ),
                    child: Icon(
                      item.$1,
                      color: const Color(0xFF25F4EE),
                      size: 19,
                    ),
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

class _AudioChoice {
  const _AudioChoice({
    required this.id,
    required this.bitrate,
    required this.label,
    required this.detail,
  });

  final String? id;
  final int bitrate;
  final String label;
  final String detail;
}

bool _isBotDetectionError(String error) {
  final lower = error.toLowerCase();
  return lower.contains('sign in to confirm') ||
      lower.contains('not a bot') ||
      lower.contains('robot') ||
      lower.contains('403') ||
      lower.contains('forbidden') ||
      lower.contains('bot detection') ||
      lower.contains('geo') ||
      lower.contains('region') ||
      lower.contains('country') ||
      lower.contains('login');
}