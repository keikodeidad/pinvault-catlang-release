import 'package:material_ui/material_ui.dart';

import '../core/app_scope.dart';
import '../core/app_state.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../core/theme.dart';
import '../widgets/common.dart';

class PreviewPage extends StatefulWidget {
  const PreviewPage({super.key, required this.preview});

  final PreviewModel preview;

  @override
  State<PreviewPage> createState() => _PreviewPageState();
}

class _PreviewPageState extends State<PreviewPage> {
  final Set<String> _selectedIds = {};
  bool _selectMode = false;
  List<PreviewItemModel> _relatedPins = [];
  bool _loadingRelated = false;
  String? _relatedError;

  void _toggleSelect(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
      _selectMode = _selectedIds.isNotEmpty;
    });
  }

  void _selectAll() {
    setState(() {
      if (_selectedIds.length == widget.preview.items.length) {
        _selectedIds.clear();
      } else {
        _selectedIds.addAll(widget.preview.items.map((e) => e.id));
      }
      _selectMode = _selectedIds.isNotEmpty;
    });
  }

  Future<void> _downloadSelected(AppState app) async {
    final selectedItems = widget.preview.items
        .where((item) => _selectedIds.contains(item.id))
        .toList(growable: false);
    if (selectedItems.isEmpty) return;

    final id = await app.startDownload(
      target: widget.preview,
      selectedItems: selectedItems,
    );
    if (!mounted) return;
    if (id != null) {
      Navigator.of(context).popUntil((route) => route.isFirst);
      showPinSnack(
        context,
        selectedItems.length > 1
            ? '${selectedItems.length} pines añadidos a la cola'
            : 'Descarga añadida a la cola',
      );
    } else if (app.error != null) {
      showPinSnack(context, app.error!, error: true);
    }
  }

  Future<void> _loadRelatedPins(AppState app) async {
    if (_relatedPins.isNotEmpty || _loadingRelated) return;
    if (widget.preview.items.isEmpty) return;
    
    // Usar el primer pin que tenga ID para buscar relacionados
    final firstPin = widget.preview.items.firstWhere(
      (item) => item.id.isNotEmpty,
      orElse: () => widget.preview.items.first,
    );
    if (firstPin.id.isEmpty) return;

    setState(() => _loadingRelated = true);
    try {
      final related = await app.fetchRelatedPins(firstPin.id, limit: 12);
      if (mounted) {
        setState(() {
          _relatedPins = related;
          _loadingRelated = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _relatedError = 'No se pudieron cargar pines relacionados';
          _loadingRelated = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isBoard = widget.preview.isBoard;

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 320,
            pinned: true,
            stretch: true,
            backgroundColor: theme.scaffoldBackgroundColor,
            leading: _selectMode
                ? IconButton(
                    onPressed: () => setState(() {
                      _selectedIds.clear();
                      _selectMode = false;
                    }),
                    icon: const Icon(Icons.close_rounded),
                  )
                : IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
            actions: _selectMode
                ? [
                    IconButton(
                      tooltip: _selectedIds.length == widget.preview.itemCount
                          ? 'Deseleccionar todo'
                          : 'Seleccionar todo',
                      onPressed: _selectAll,
                      icon: Icon(
                        _selectedIds.length == widget.preview.itemCount
                            ? Icons.check_box_outline_blank_rounded
                            : Icons.check_box_rounded,
                      ),
                    ),
                  ]
                : (isBoard
                    ? [
                        IconButton(
                          tooltip: 'Seleccionar pines',
                          onPressed: () => setState(() => _selectMode = true),
                          icon: const Icon(Icons.checklist_rounded),
                        ),
                      ]
                    : null),
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  ThumbImage(
                    url: widget.preview.cover,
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
                          label: networkLabel(widget.preview.network),
                          icon: Icons.push_pin_rounded,
                          color: PinColors.accent,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          widget.preview.title,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.headlineMedium?.copyWith(
                            color: Colors.white,
                          ),
                        ),
                        if ((widget.preview.subtitle ?? '').isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            widget.preview.subtitle!,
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
                    text: isBoard
                        ? '${widget.preview.total} pines en el tablero'
                        : '${widget.preview.mediaCount} archivos',
                    icon: Icons.photo_library_rounded,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Pill(
                    text: '${widget.preview.itemCount} en vista previa',
                    icon: Icons.visibility_rounded,
                  ),
                  if (_selectMode) ...[
                    const SizedBox(width: 8),
                    Pill(
                      text: '${_selectedIds.length} seleccionados',
                      icon: Icons.check_circle_rounded,
                      color: PinColors.mint,
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (widget.preview.items.isEmpty)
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
            SliverList(
              delegate: SliverChildListDelegate([
                // Grid principal de pines
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 0.62,
                    ),
                    itemCount: widget.preview.items.length,
                    itemBuilder: (context, index) {
                      final item = widget.preview.items[index];
                      final isSelected = _selectedIds.contains(item.id);
                      return _PreviewTile(
                        item: item,
                        isSelected: isSelected,
                        onTap: _selectMode ? () => _toggleSelect(item.id) : null,
                      );
                    },
                  ),
                ),
                // Sección de pines relacionados
                if (widget.preview.network == 'pinterest' && widget.preview.items.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  _RelatedPinsSection(
                    relatedPins: _relatedPins,
                    loading: _loadingRelated,
                    error: _relatedError,
                    onLoad: () => _loadRelatedPins(app),
                    onPinTap: (pin) {
                      // Analizar el pin relacionado
                      final navigator = Navigator.of(context, rootNavigator: true);
                      app.analyze('https://www.pinterest.com/pin/${pin.id}/').then((preview) {
                        if (preview != null && mounted) {
                          navigator.pushReplacement(
                            MaterialPageRoute(builder: (_) => PreviewPage(preview: preview)),
                          );
                        }
                      });
                    },
                  ),
                ],
                const SizedBox(height: 100), // Espacio para la barra inferior
              ]),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: _selectMode
              ? FilledButton.icon(
                  onPressed: _selectedIds.isEmpty ? null : () => _downloadSelected(app),
                  icon: const Icon(Icons.download_rounded),
                  label: Text('Descargar ${_selectedIds.length} pines'),
                )
              : FilledButton.icon(
                  onPressed: () async {
                    final id = await app.startDownload(target: widget.preview);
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
                    isBoard ? 'Descargar tablero completo' : 'Descargar',
                  ),
                ),
        ),
      ),
    );
  }
}

class _PreviewTile extends StatelessWidget {
  const _PreviewTile({
    required this.item,
    this.isSelected = false,
    this.onTap,
  });

  final PreviewItemModel item;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: ClipRRect(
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
              if (onTap != null)
                Positioned(
                  top: 6,
                  right: 6,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: isSelected ? PinColors.accent : Colors.black.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected ? Colors.transparent : Colors.white70,
                        width: 2,
                      ),
                    ),
                    child: isSelected
                        ? const Icon(Icons.check_rounded, color: Colors.white, size: 16)
                        : null,
                  ),
                ),
              if (isSelected)
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      color: PinColors.accent.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RelatedPinsSection extends StatelessWidget {
  const _RelatedPinsSection({
    required this.relatedPins,
    required this.loading,
    required this.error,
    required this.onLoad,
    required this.onPinTap,
  });

  final List<PreviewItemModel> relatedPins;
  final bool loading;
  final String? error;
  final VoidCallback onLoad;
  final ValueChanged<PreviewItemModel> onPinTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (relatedPins.isEmpty && !loading && error == null) {
      return SurfaceCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome_rounded, color: PinColors.accent, size: 20),
                const SizedBox(width: 8),
                Text('Pines relacionados', style: theme.textTheme.titleMedium),
                const Spacer(),
                TextButton.icon(
                  onPressed: onLoad,
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Cargar'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Descubre contenido similar basado en este pin',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      );
    }

    if (loading) {
      return SurfaceCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome_rounded, color: PinColors.accent, size: 20),
                const SizedBox(width: 8),
                Text('Pines relacionados', style: theme.textTheme.titleMedium),
                const Spacer(),
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: PinColors.accent),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 80,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: 6,
                itemBuilder: (_, _) => Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Container(
                    width: 80,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (error != null) {
      return SurfaceCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome_rounded, color: PinColors.accent, size: 20),
                const SizedBox(width: 8),
                Text('Pines relacionados', style: theme.textTheme.titleMedium),
                const Spacer(),
                TextButton.icon(
                  onPressed: onLoad,
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Reintentar'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(error!, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error)),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Row(
            children: [
              Icon(Icons.auto_awesome_rounded, color: PinColors.accent, size: 20),
              const SizedBox(width: 8),
              Text('Pines relacionados', style: theme.textTheme.titleMedium),
            ],
          ),
        ),
        SizedBox(
          height: 120,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
            itemCount: relatedPins.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final pin = relatedPins[index];
              return _RelatedPinCard(pin: pin, onTap: () => onPinTap(pin));
            },
          ),
        ),
      ],
    );
  }
}

class _RelatedPinCard extends StatelessWidget {
  const _RelatedPinCard({required this.pin, required this.onTap});

  final PreviewItemModel pin;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 80,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: theme.colorScheme.outline.withValues(alpha: 0.3),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ThumbImage(
                        url: pin.thumbnail,
                        icon: pin.isVideo
                            ? Icons.play_circle_fill_rounded
                            : Icons.image_rounded,
                      ),
                      if (pin.isVideo)
                        Center(
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.5),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 18,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 6, 6, 8),
                child: Text(
                  pin.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(fontSize: 10),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
