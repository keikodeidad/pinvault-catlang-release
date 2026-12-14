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

class YoutubeScreen extends StatefulWidget {
  const YoutubeScreen({super.key});

  @override
  State<YoutubeScreen> createState() => _YoutubeScreenState();
}

class _YoutubeScreenState extends State<YoutubeScreen> {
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
      setState(() => error = 'Pega un enlace de YouTube primero.');
      return;
    }
    if (detectNetwork(url) != 'youtube') {
      setState(() => error = 'Ese enlace no es de YouTube.');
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
      final result = await app.resolveYouTube(url);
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

  bool _isBotDetectionError(String error) {
    final lower = error.toLowerCase();
    return lower.contains('sign in to confirm') ||
        lower.contains('not a bot') ||
        lower.contains('robot') ||
        lower.contains('403') ||
        lower.contains('forbidden') ||
        lower.contains('bot detection');
  }

  int? _defaultHeight(YouTubeVideoModel value) {
    if (value.videoQualities.isEmpty) return null;
    for (final quality in value.videoQualities) {
      if (quality.height == 1080) return quality.height;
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
    if (value.isLive) {
      showPinSnack(
        context,
        'Espera a que termine el directo para descargarlo.',
        error: true,
      );
      return;
    }
    final app = AppScope.of(context);
    final quality = _selectedVideo;
    setState(() => starting = true);
    final id = await app.startYouTubeDownload(
      url: value.url,
      mode: mode,
      height: mode == 'video' ? (quality?.height ?? 0) : 0,
      formatId: mode == 'video' ? quality?.formatId : null,
      audioFormatId:
          mode == 'audio' && mp3Bitrate == 0 ? audioFormatId : null,
      mp3Bitrate: mode == 'audio' ? mp3Bitrate : 0,
      client: value.client,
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

  Future<void> _connectSession(AppState app) async {
    final session = await app.connectYouTube();
    if (!mounted) return;
    if (session == null) {
      showPinSnack(
        context,
        app.error ?? 'No pude abrir el navegador.',
        error: true,
      );
      return;
    }
    if (session.hasSession) {
      showPinSnack(
        context,
        session.loggedIn
            ? 'Sesión de YouTube conectada'
            : 'Cookies guardadas. Inicia sesión en YouTube para más compatibilidad.',
      );
    }
  }

  Future<void> _clearSession(AppState app) async {
    await app.clearYouTubeSession();
    if (!mounted) return;
    showPinSnack(context, 'Sesión de YouTube cerrada');
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final theme = Theme.of(context);
    final value = video;
    final recent = app.jobs.values.where((job) => job.isYouTube).toList()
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
                gradient: PinGradients.networkYoutube,
                borderRadius: BorderRadius.circular(9),
              ),
              child: const Icon(
                Icons.play_arrow_rounded,
                color: Colors.white,
                size: 21,
              ),
            ),
            const SizedBox(width: 9),
            const Text('YouTube'),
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
            'Video o audio, con todas las resoluciones y pistas que publique YouTube '
            '(incluidos 4K y Shorts).',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          _sessionCard(theme, app),
          const SizedBox(height: 12),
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
              onConnect: () => _connectSession(app),
            ),
          ],
          if (value != null && !loading) ...[
            const SizedBox(height: 16),
            _videoCard(theme, value),
          ],
          if (recent.isNotEmpty) ...[
            const SizedBox(height: 22),
            SectionTitle(
              title: 'Cola de YouTube',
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

  Widget _sessionCard(ThemeData theme, AppState app) {
    final session = app.youtubeSession;
    final connected = session.hasSession;
    final loggedIn = session.loggedIn;
    final accent = loggedIn ? const Color(0xFF34C759) : PinColors.amber;
    final title = loggedIn
        ? 'Sesión de YouTube conectada'
        : connected
            ? 'Cookies guardadas, sin cuenta'
            : 'Evita el bloqueo anti-bot';
    final subtitle = loggedIn
        ? '${session.detail}. yt-dlp usará estas cookies al analizar y descargar.'
        : connected
            ? 'Detectamos cookies de YouTube pero no una cuenta iniciada. '
                'Abre el navegador e inicia sesión para que yt-dlp pueda usar la sesión.'
            : 'YouTube a veces pide verificar que no eres un robot. '
                'Conecta tu cuenta en el navegador integrado y reutilizaremos sus cookies.';
    return SurfaceCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: accent.withValues(alpha: 0.3)),
            ),
            child: Icon(
              loggedIn ? Icons.verified_user_rounded : Icons.shield_outlined,
              size: 19,
              color: accent,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleMedium),
                const SizedBox(height: 3),
                Text(subtitle, style: theme.textTheme.bodySmall),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: app.connectingSession
                          ? null
                          : () => _connectSession(app),
                      icon: app.connectingSession
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(
                              connected
                                  ? Icons.refresh_rounded
                                  : Icons.login_rounded,
                              size: 18,
                            ),
                      label: Text(
                        app.connectingSession
                            ? 'Abriendo…'
                            : loggedIn
                                ? 'Renovar sesión'
                                : connected
                                    ? 'Iniciar sesión'
                                    : 'Conectar cuenta',
                      ),
                    ),
                    if (connected)
                      OutlinedButton.icon(
                        onPressed: app.connectingSession
                            ? null
                            : () => _clearSession(app),
                        icon: const Icon(Icons.logout_rounded, size: 18),
                        label: const Text('Cerrar sesión'),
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
                label: 'YouTube',
                icon: Icons.play_circle_fill_rounded,
                color: Color(0xFFFF5252),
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
              hintText: 'youtube.com/watch?v=… o youtu.be/…',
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
              'Acepta videos normales y Shorts. Las listas se abren video por video.',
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
                  label: 'YouTube',
                  icon: Icons.play_circle_fill_rounded,
                  color: const Color(0xFFFF5252),
                ),
              ),
              if (value.duration > 0)
                Positioned(
                  right: 12,
                  bottom: 12,
                  child: _OverlayTag(text: formatDuration(value.duration)),
                ),
              if (value.isLive)
                const Positioned(
                  right: 12,
                  top: 12,
                  child: _OverlayTag(text: 'EN VIVO', color: Color(0xFFFF3B3B)),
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
                    if (value.duration > 0 && value.duration <= 60)
                      const Pill(
                        text: 'Short',
                        icon: Icons.bolt_rounded,
                        color: PinColors.amber,
                      ),
                  ],
                ),
                if (value.isLive) ...[
                  const SizedBox(height: 14),
                  _Warning(
                    message:
                        'Este directo todavía no se puede descargar. Vuelve cuando haya terminado.',
                  ),
                ],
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
                      'YouTube no publicó formatos de video para este enlace.',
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
                    onPressed: starting || value.isLive ? null : _download,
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
  const _OverlayTag({required this.text, this.color = Colors.black});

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
                Text('Leyendo YouTube…', style: theme.textTheme.titleMedium),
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
  const _ErrorCard({
    required this.message,
    this.onRetry,
    this.onConnect,
    this.showRetry = false,
  });

  final String message;
  final VoidCallback? onRetry;
  final VoidCallback? onConnect;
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
                    'YouTube está bloqueando esta conexión. Conecta tu cuenta para usar tus cookies o reintenta con otro cliente.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (onConnect != null)
                  FilledButton.icon(
                    onPressed: onConnect,
                    icon: const Icon(Icons.login_rounded, size: 18),
                    label: const Text('Conectar cuenta'),
                  ),
                OutlinedButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Reintentar'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Warning extends StatelessWidget {
  const _Warning({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: PinColors.amber.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: PinColors.amber.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline_rounded, size: 18, color: PinColors.amber),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface,
              ),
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
    const items = [
      (
        Icons.link_rounded,
        'Pega un video o un Short',
        'También acepta enlaces youtu.be y videos que empiezan en directo.',
      ),
      (
        Icons.high_quality_rounded,
        'Todas las calidades',
        'Se listan las resoluciones reales, incluidas 1440p y 2160p, y todas las pistas de audio.',
      ),
      (
        Icons.audio_file_rounded,
        'Video o solo audio',
        'Elige la pista original (M4A/Opus) o convierte a MP3 con FFmpeg.',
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
          subtitle: 'Contenido público; la cuenta es opcional',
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
                      color: const Color(0xFFFF5252).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: const Color(0xFFFF5252).withValues(alpha: 0.28),
                      ),
                    ),
                    child: Icon(
                      item.$1,
                      color: const Color(0xFFFF5252),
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
