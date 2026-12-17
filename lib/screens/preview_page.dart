import 'package:material_ui/material_ui.dart';

import '../core/app_scope.dart';
import '../core/app_state.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../core/pinvault_core.dart';
import '../core/theme.dart';
import '../widgets/common.dart';

class PreviewPage extends StatefulWidget {
  const PreviewPage({super.key, required this.preview});

  final PreviewModel preview;

  @override
  State<PreviewPage> createState() => _PreviewPageState();
}

class _PreviewPageState extends State<PreviewPage> {
  static const int _relatedLimit = 40;
  final Set<String> _selectedIds = {};
  bool _selectMode = false;
  List<PreviewItemModel> _relatedPins = [];
  bool _loadingRelated = false;
  String? _relatedError;
  final Set<String> _relatedSelectedIds = {};
  bool _relatedSelectMode = false;
  bool _startingRelated = false;
  bool _autoLoadRequested = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_autoLoadRequested) return;
    _autoLoadRequested = true;
    if (widget.preview.network != 'pinterest') return;
    final app = AppScope.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadRelatedPins(app);
    });
  }

  void _toggleSelect(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
      _selectMode = _selectedIds.isNotEmpty;
      if (_selectMode) {
        _relatedSelectMode = false;
        _relatedSelectedIds.clear();
      }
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
      if (_selectMode) {
        _relatedSelectMode = false;
        _relatedSelectedIds.clear();
      }
    });
  }

  void _toggleRelatedSelect(String id) {
    if (id.isEmpty) return;
    setState(() {
      if (_relatedSelectedIds.contains(id)) {
        _relatedSelectedIds.remove(id);
      } else {
        _relatedSelectedIds.add(id);
      }
      _selectMode = false;
      _selectedIds.clear();
    });
  }

  void _setRelatedSelectMode(bool value) {
    setState(() {
      _relatedSelectMode = value;
      if (!value) {
        _relatedSelectedIds.clear();
      } else {
        _selectMode = false;
        _selectedIds.clear();
      }
    });
  }

  void _selectFirstRelated(int count) {
    final ids = _relatedPins
        .map((pin) => pin.id)
        .where((id) => id.isNotEmpty)
        .toList(growable: false);
    setState(() {
      _relatedSelectMode = true;
      _selectMode = false;
      _selectedIds.clear();
      _relatedSelectedIds
        ..clear()
        ..addAll(ids.take(count));
    });
  }

  void _clearRelatedSelection() {
    setState(() => _relatedSelectedIds.clear());
  }

  Future<void> _openRelatedPin(PreviewItemModel pin) async {
    if (_relatedSelectMode) {
      _toggleRelatedSelect(pin.id);
      return;
    }
    final app = AppScope.of(context);
    final navigator = Navigator.of(context, rootNavigator: true);
    final preview = await app.openPinPreview(pin.id);
    if (!mounted) return;
    if (preview != null) {
      navigator.pushReplacement(
        MaterialPageRoute(builder: (_) => PreviewPage(preview: preview)),
      );
    } else if (app.error != null) {
      showPinSnack(context, app.error!, error: true);
    }
  }

  Future<void> _downloadRelatedSelected(AppState app) async {
    if (_startingRelated) return;
    final orderedIds = _relatedPins
        .map((pin) => pin.id)
        .where((id) => id.isNotEmpty && _relatedSelectedIds.contains(id))
        .toList(growable: false);
    if (orderedIds.isEmpty) return;
    setState(() => _startingRelated = true);
    final title = widget.preview.title.trim();
    final id = await app.startPinSelection(
      pinIds: orderedIds,
      title: title.isNotEmpty ? 'Relacionados de $title' : 'Pines relacionados',
    );
    if (!mounted) return;
    setState(() => _startingRelated = false);
    if (id != null) {
      Navigator.of(context).popUntil((route) => route.isFirst);
      showPinSnack(
        context,
        orderedIds.length == 1
            ? 'Relacionado añadido a la cola'
            : '${orderedIds.length} relacionados añadidos a la cola',
      );
    } else if (app.error != null) {
      showPinSnack(context, app.error!, error: true);
    }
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

  /// ID numérico con el que RelatedPinFeed puede buscar relacionados. Los
  /// pines venidos de "relacionados" usan IDs codificados ("e1_...") que la
  /// API no acepta, así que para ellos no mostramos la sección.
  String? _relatedSourceId() {
    final preview = widget.preview;
    final canonical = RegExp(r'/pin/(\d+)').firstMatch(preview.url)?.group(1);
    if (canonical != null && canonical.isNotEmpty) return canonical;
    for (final item in preview.items) {
      if (RegExp(r'^\d+$').hasMatch(item.id)) return item.id;
    }
    return null;
  }

  Future<void> _loadRelatedPins(AppState app) async {
    if (_loadingRelated || _relatedPins.isNotEmpty) return;
    if (widget.preview.items.isEmpty) return;
    final pinId = _relatedSourceId();
    if (pinId == null) return;

    setState(() {
      _loadingRelated = true;
      _relatedError = null;
    });
    try {
      final related = await app.fetchRelatedPins(pinId, limit: _relatedLimit);
      if (!mounted) return;
      setState(() {
        _relatedPins = related;
        _loadingRelated = false;
        _relatedSelectedIds.removeWhere(
          (id) => !related.any((pin) => pin.id == id),
        );
        if (_relatedPins.isEmpty) {
          _relatedSelectMode = false;
          _relatedSelectedIds.clear();
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _relatedError = readableError(e);
        _loadingRelated = false;
      });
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
                : _relatedSelectMode
                    ? IconButton(
                        onPressed: () => _setRelatedSelectMode(false),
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
                          onPressed: () => setState(() {
                            _selectMode = true;
                            _relatedSelectMode = false;
                            _relatedSelectedIds.clear();
                          }),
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
                if (widget.preview.network == 'pinterest' &&
                    widget.preview.items.isNotEmpty &&
                    _relatedSourceId() != null) ...[
                  const SizedBox(height: 24),
                  _RelatedPinsSection(
                    relatedPins: _relatedPins,
                    loading: _loadingRelated,
                    error: _relatedError,
                    onLoad: () => _loadRelatedPins(app),
                    selectMode: _relatedSelectMode,
                    selectedIds: _relatedSelectedIds,
                    onToggleSelectMode: () =>
                        _setRelatedSelectMode(!_relatedSelectMode),
                    onToggleSelect: _toggleRelatedSelect,
                    onSelectFirst: _selectFirstRelated,
                    onClearSelection: _clearRelatedSelection,
                    onPinTap: _openRelatedPin,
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
          child: _relatedSelectMode
              ? Row(
                  children: [
                    OutlinedButton(
                      onPressed: _startingRelated
                          ? null
                          : () => _setRelatedSelectMode(false),
                      child: const Text('Cancelar'),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _relatedSelectedIds.isEmpty || _startingRelated
                            ? null
                            : () => _downloadRelatedSelected(app),
                        icon: _startingRelated
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.download_rounded),
                        label: Text(
                          _relatedSelectedIds.isEmpty
                              ? 'Elige relacionados'
                              : 'Descargar ${_relatedSelectedIds.length} relacionados',
                        ),
                      ),
                    ),
                  ],
                )
              : _selectMode
                  ? FilledButton.icon(
                      onPressed: _selectedIds.isEmpty
                          ? null
                          : () => _downloadSelected(app),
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
    required this.selectMode,
    required this.selectedIds,
    required this.onToggleSelectMode,
    required this.onToggleSelect,
    required this.onSelectFirst,
    required this.onClearSelection,
  });

  final List<PreviewItemModel> relatedPins;
  final bool loading;
  final String? error;
  final VoidCallback onLoad;
  final ValueChanged<PreviewItemModel> onPinTap;
  final bool selectMode;
  final Set<String> selectedIds;
  final VoidCallback onToggleSelectMode;
  final ValueChanged<String> onToggleSelect;
  final ValueChanged<int> onSelectFirst;
  final VoidCallback onClearSelection;

  List<int> _quickCounts(int total) =>
      <int>[5, 10, 20].where((n) => n > 0 && n < total).toList(growable: false);

  Widget _header(ThemeData theme, {Widget? trailing}) {
    return Row(
      children: [
        const Icon(Icons.auto_awesome_rounded, color: PinColors.accent, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            relatedPins.isEmpty
                ? 'Pines relacionados'
                : 'Pines relacionados (${relatedPins.length})',
            style: theme.textTheme.titleMedium,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        ?trailing,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (relatedPins.isEmpty && !loading && error == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: SurfaceCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _header(
                theme,
                trailing: TextButton.icon(
                  onPressed: onLoad,
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Cargar'),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Descubre contenido similar basado en este pin',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      );
    }

    if (loading) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: SurfaceCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _header(
                theme,
                trailing: const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: PinColors.accent,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.62,
                ),
                itemCount: 6,
                itemBuilder: (_, _) => Container(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (error != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: SurfaceCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _header(
                theme,
                trailing: TextButton.icon(
                  onPressed: onLoad,
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Reintentar'),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                error!,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.error),
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _header(
            theme,
            trailing: TextButton.icon(
              onPressed: onToggleSelectMode,
              icon: Icon(
                selectMode ? Icons.close_rounded : Icons.checklist_rounded,
                size: 17,
              ),
              label: Text(selectMode ? 'Cancelar' : 'Seleccionar'),
            ),
          ),
          Text(
            selectMode
                ? '${selectedIds.length} de ${relatedPins.length} seleccionados'
                : 'Toca para abrir; usa Seleccionar para descargar varios.',
            style: theme.textTheme.bodySmall,
          ),
          if (selectMode) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final n in _quickCounts(relatedPins.length))
                  ActionChip(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => onSelectFirst(n),
                    label: Text('Primeros $n'),
                  ),
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => onSelectFirst(relatedPins.length),
                  label: Text('Todos (${relatedPins.length})'),
                ),
                if (selectedIds.isNotEmpty)
                  ActionChip(
                    visualDensity: VisualDensity.compact,
                    onPressed: onClearSelection,
                    label: const Text('Ninguno'),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 0.62,
            ),
            itemCount: relatedPins.length,
            itemBuilder: (context, index) {
              final pin = relatedPins[index];
              return _RelatedPinCard(
                pin: pin,
                selectMode: selectMode,
                isSelected: selectedIds.contains(pin.id),
                onTap: () => onPinTap(pin),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _RelatedPinCard extends StatelessWidget {
  const _RelatedPinCard({
    required this.pin,
    required this.onTap,
    this.selectMode = false,
    this.isSelected = false,
  });

  final PreviewItemModel pin;
  final VoidCallback onTap;
  final bool selectMode;
  final bool isSelected;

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
                url: pin.thumbnail,
                icon: pin.isVideo
                    ? Icons.play_circle_fill_rounded
                    : Icons.image_rounded,
              ),
              if (pin.isVideo)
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
                  padding: const EdgeInsets.fromLTRB(8, 18, 8, 7),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Color(0xD9000000)],
                    ),
                  ),
                  child: Text(
                    pin.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      height: 1.15,
                    ),
                  ),
                ),
              ),
              if (isSelected)
                Positioned.fill(
                  child: IgnorePointer(
                    child: Container(
                      decoration: BoxDecoration(
                        color: PinColors.accent.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: PinColors.accent, width: 2),
                      ),
                    ),
                  ),
                ),
              if (selectMode)
                Positioned(
                  top: 6,
                  right: 6,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? PinColors.accent
                          : Colors.black.withValues(alpha: 0.5),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isSelected ? Colors.transparent : Colors.white70,
                        width: 2,
                      ),
                    ),
                    child: isSelected
                        ? const Icon(
                            Icons.check_rounded,
                            color: Colors.white,
                            size: 17,
                          )
                        : null,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}