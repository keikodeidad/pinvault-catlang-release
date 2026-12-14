import 'package:material_ui/material_ui.dart';

import '../core/app_scope.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../core/theme.dart';
import '../widgets/common.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppScope.of(context).refreshEngineStatus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final theme = Theme.of(context);
    final settings = app.settings;

    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          const SectionTitle(
            title: 'Salida',
            subtitle: 'Dónde y cómo se guardan los archivos',
          ),
          SurfaceCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                _SettingRow(
                  icon: Icons.folder_rounded,
                  title: 'Carpeta principal',
                  subtitle:
                      'Pictures/${settings.folder} · Movies/${settings.folder} · Music/${settings.folder}',
                  onTap: () => _editFolder(context, settings),
                  trailing: const Icon(Icons.edit_rounded, size: 17),
                ),
                const Divider(height: 22),
                _SettingRow(
                  icon: Icons.layers_rounded,
                  title: 'Subcarpeta por tablero',
                  subtitle: 'Cada tablero crea su propia carpeta',
                  trailing: Switch(
                    value: true,
                    onChanged: null,
                  ),
                ),
                const Divider(height: 22),
                _SettingRow(
                  icon: Icons.movie_rounded,
                  title: 'Incluir videos',
                  subtitle: 'Descarga HLS con yt-dlp y FFmpeg',
                  trailing: Switch(
                    value: settings.includeVideos,
                    onChanged: (value) => app.updateSettings(
                      settings.copyWith(includeVideos: value),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const SectionTitle(
            title: 'Calidad',
            subtitle: 'Se aplica al analizar y descargar',
          ),
          SurfaceCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Resolución de imágenes', style: theme.textTheme.titleMedium),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final quality in const ['orig', '736', '474'])
                      ChoiceChip(
                        label: Text(qualityLabel(quality)),
                        selected: settings.imageQuality == quality,
                        onSelected: (_) => app.updateSettings(
                          settings.copyWith(imageQuality: quality),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Text(
                      'Máximo de elementos',
                      style: theme.textTheme.titleMedium,
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: PinColors.accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${settings.maxItems}',
                        style: const TextStyle(
                          color: PinColors.accent,
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: settings.maxItems.toDouble().clamp(20, 1000),
                  min: 20,
                  max: 1000,
                  divisions: 49,
                  label: '${settings.maxItems}',
                  onChanged: (value) => setState(() {
                    app.settings =
                        app.settings.copyWith(maxItems: value.round());
                  }),
                  onChangeEnd: (value) => app.updateSettings(
                    app.settings.copyWith(maxItems: value.round()),
                  ),
                ),
                Text(
                  'Para tableros grandes. Se guarda por partes de 50.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const SectionTitle(title: 'Apariencia'),
          SurfaceCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Tema', style: theme.textTheme.titleMedium),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final mode in const ['dark', 'light', 'system'])
                      ChoiceChip(
                        label: Text(switch (mode) {
                          'light' => 'Claro',
                          'system' => 'Sistema',
                          _ => 'Oscuro',
                        }),
                        selected: settings.themeMode == mode,
                        onSelected: (_) => app.updateSettings(
                          settings.copyWith(themeMode: mode),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const SectionTitle(
            title: 'Motor',
            subtitle: 'yt-dlp + FFmpeg para video y audio',
          ),
          SurfaceCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                _SettingRow(
                  icon: Icons.bolt_rounded,
                  title: 'Estado del motor',
                  subtitle: app.engineState == 'updating'
                      ? (app.engineMessage ?? 'Actualizando yt-dlp…')
                      : app.engineState == 'ready'
                          ? (app.engineVersion != null
                              ? 'yt-dlp ${app.engineVersion} · listo'
                              : 'Inicializado y listo')
                          : (app.engineMessage ??
                              'Se inicializa al descargar el primer video'),
                  trailing: NetworkBadge(
                    label: app.engineState == 'updating'
                        ? 'Actualizando'
                        : app.engineState == 'ready'
                            ? 'Listo'
                            : 'En espera',
                    icon: app.engineState == 'updating'
                        ? Icons.sync_rounded
                        : app.engineState == 'ready'
                            ? Icons.check_circle_rounded
                            : Icons.hourglass_empty_rounded,
                    color: app.engineState == 'ready'
                        ? PinColors.mint
                        : PinColors.amber,
                    compact: true,
                  ),
                ),
                const Divider(height: 22),
                _SettingRow(
                  icon: Icons.phone_android_rounded,
                  title: 'Comprobar motor',
                  subtitle: 'Inicia yt-dlp y muestra su estado real',
                  onTap: () async {
                    await app.initEngine();
                    if (!context.mounted) return;
                    showPinSnack(
                      context,
                      app.engineState == 'ready'
                          ? 'El motor ya está listo.'
                          : (app.engineMessage ??
                              'El motor se prepara en la primera descarga de video.'),
                      error: app.engineState != 'ready',
                    );
                  },
                  trailing: const Icon(Icons.refresh_rounded, size: 18),
                ),
                const Divider(height: 22),
                _SettingRow(
                  icon: Icons.system_update_rounded,
                  title: 'Actualizar yt-dlp',
                  subtitle: app.engineBundledVersion != null
                      ? 'Incluido: ${app.engineBundledVersion} · busca la última versión estable'
                      : 'Busca la última versión estable en GitHub',
                  onTap: app.engineState == 'updating'
                      ? null
                      : () async {
                          final ok = await app.updateEngine();
                          if (!context.mounted) return;
                          showPinSnack(
                            context,
                            ok
                                ? 'yt-dlp listo${app.engineVersion != null ? ': ${app.engineVersion}' : ''}'
                                : (app.engineMessage ??
                                    'No pude actualizar yt-dlp.'),
                            error: !ok,
                          );
                        },
                  trailing: app.engineState == 'updating'
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.download_rounded, size: 18),
                ),
                const Divider(height: 22),
                _SettingRow(
                  icon: Icons.verified_user_rounded,
                  title: 'Sesión de YouTube',
                  subtitle: app.youtubeSession.hasSession
                      ? '${app.youtubeSession.detail} · cookies para yt-dlp'
                      : 'Opcional · conecta tu cuenta para evitar bloqueos anti-bot',
                  onTap: app.connectingSession
                      ? null
                      : () async {
                          final session = await app.connectYouTube();
                          if (!context.mounted) return;
                          if (session == null) {
                            showPinSnack(
                              context,
                              app.error ?? 'No pude abrir el navegador.',
                              error: true,
                            );
                            return;
                          }
                          showPinSnack(
                            context,
                            session.loggedIn
                                ? 'Sesión de YouTube conectada'
                                : 'Cookies guardadas. Inicia sesión en YouTube para más compatibilidad.',
                          );
                        },
                  trailing: app.connectingSession
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          app.youtubeSession.hasSession
                              ? Icons.refresh_rounded
                              : Icons.login_rounded,
                          size: 18,
                        ),
                ),
                if (app.youtubeSession.hasSession) ...[
                  const Divider(height: 22),
                  _SettingRow(
                    icon: Icons.logout_rounded,
                    title: 'Cerrar sesión de YouTube',
                    subtitle: 'Borra las cookies guardadas de la app',
                    onTap: () async {
                      await app.clearYouTubeSession();
                      if (!context.mounted) return;
                      showPinSnack(context, 'Sesión de YouTube cerrada');
                    },
                    trailing: const Icon(Icons.delete_outline_rounded, size: 18),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),
          SurfaceCard(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const PinLogo(size: 42, showShadow: false),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Pinvault+ 1.0.0', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 2),
                      Text(
                        'Pinterest, TikTok, X y YouTube en la misma app. Contenido público; guarda solo lo que tengas permiso de usar.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Center(
            child: TextButton.icon(
              onPressed: () async {
                await app.updateSettings(SettingsModel.defaults);
                if (!context.mounted) return;
                showPinSnack(context, 'Ajustes restaurados');
              },
              icon: const Icon(Icons.restart_alt_rounded, size: 18),
              label: const Text('Restaurar ajustes'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _editFolder(BuildContext context, SettingsModel settings) async {
    final app = AppScope.of(context);
    final controller = TextEditingController(text: settings.folder);
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Carpeta principal'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: controller,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(hintText: 'Pinvault+'),
            ),
            const SizedBox(height: 10),
            Text(
              'Se creará dentro de Pictures, Movies y Music.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null) return;
    await app.updateSettings(
      settings.copyWith(
        folder: value.isEmpty ? 'Pinvault+' : value,
      ),
    );
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final content = Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 18, color: scheme.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleMedium),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: theme.textTheme.bodySmall,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), trailing!],
      ],
    );
    if (onTap == null) return content;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: content,
    );
  }
}
