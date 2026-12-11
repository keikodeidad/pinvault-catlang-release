import 'package:material_ui/material_ui.dart';

import '../core/app_scope.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../core/theme.dart';
import '../widgets/common.dart';

class PreviewPage extends StatelessWidget {
  const PreviewPage({super.key, required this.preview});

  final PreviewModel preview;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 320,
            pinned: true,
            stretch: true,
            backgroundColor: theme.scaffoldBackgroundColor,
            leading: IconButton(
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  ThumbImage(
                    url: preview.cover,
                    icon: Icons.push_pin_rounded,
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Color(0xE6000000)],
                        stops: [0.35, 1],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 18,
                    right: 18,
                    bottom: 18,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        NetworkBadge(
                          label: networkLabel(preview.network),
                          icon: Icons.push_pin_rounded,
                          color: PinColors.accent,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          preview.title,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.headlineMedium?.copyWith(
                            color: Colors.white,
                          ),
                        ),
                        if ((preview.subtitle ?? '').isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            preview.subtitle!,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            sliver: SliverToBoxAdapter(
              child: Row(
                children: [
                  Pill(
                    text: preview.isBoard
                        ? '${preview.total} pines en el tablero'
                        : '${preview.mediaCount} archivos',
                    icon: Icons.photo_library_rounded,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Pill(
                    text: '${preview.itemCount} en vista previa',
                    icon: Icons.visibility_rounded,
                  ),
                ],
              ),
            ),
          ),
          if (preview.items.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: const EmptyState(
                icon: Icons.image_not_supported_rounded,
                title: 'Sin vista previa',
                message:
                    'Pinterest no devolvió miniaturas, pero la descarga puede funcionar igual.',
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.62,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final item = preview.items[index];
                    return _PreviewTile(item: item);
                  },
                  childCount: preview.items.length,
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            onPressed: () async {
              final id = await app.startDownload(target: preview);
              if (!context.mounted) return;
              if (id != null) {
                Navigator.of(context).popUntil((route) => route.isFirst);
                showPinSnack(context, 'Descarga añadida a la cola');
              } else if (app.error != null) {
                showPinSnack(context, app.error!, error: true);
              }
            },
            icon: const Icon(Icons.download_rounded),
            label: Text(
              preview.isBoard ? 'Descargar tablero completo' : 'Descargar',
            ),
          ),
        ),
      ),
    );
  }
}

class _PreviewTile extends StatelessWidget {
  const _PreviewTile({required this.item});

  final PreviewItemModel item;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ThumbImage(
            url: item.thumbnail,
            icon: item.isVideo
                ? Icons.play_circle_fill_rounded
                : Icons.image_rounded,
          ),
          if (item.isVideo)
            Center(
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
            ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0xB3000000)],
                ),
              ),
              child: Row(
                children: [
                  if (item.mediaCount > 1)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${item.mediaCount}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  const Spacer(),
                  Icon(
                    item.isVideo
                        ? Icons.videocam_rounded
                        : Icons.image_rounded,
                    size: 11,
                    color: Colors.white70,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
