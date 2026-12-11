import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../core/app_scope.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../core/theme.dart';
import 'common.dart';

class LinkAnalyzerCard extends StatefulWidget {
  const LinkAnalyzerCard({
    super.key,
    required this.onAnalyzed,
    this.compact = false,
    this.controller,
    this.autoAnalyze = false,
  });

  final ValueChanged<PreviewModel> onAnalyzed;
  final bool compact;
  final TextEditingController? controller;
  final bool autoAnalyze;

  @override
  State<LinkAnalyzerCard> createState() => LinkAnalyzerCardState();
}

class LinkAnalyzerCardState extends State<LinkAnalyzerCard> {
  late final TextEditingController controller;
  String network = 'unknown';
  bool _ownsController = false;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    controller = widget.controller ?? TextEditingController();
    controller.addListener(_syncNetwork);
    _syncNetwork();
    if (widget.autoAnalyze) {
      WidgetsBinding.instance.addPostFrameCallback((_) => analyze());
    }
  }

  void _syncNetwork() {
    final next = detectNetwork(controller.text);
    if (next != network && mounted) {
      setState(() => network = next);
    }
  }

  @override
  void dispose() {
    controller.removeListener(_syncNetwork);
    if (_ownsController) controller.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.trim().isEmpty) return;
    final url = extractUrl(text);
    controller.text = url;
    controller.selection = TextSelection.collapsed(offset: url.length);
    setState(() => network = detectNetwork(url));
  }

  Future<void> analyze() async {
    final app = AppScope.of(context);
    if (app.analyzing) return;
    final url = extractUrl(controller.text);
    if (url.isEmpty) {
      showPinSnack(context, 'Pega un enlace de Pinterest primero.', error: true);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => network = detectNetwork(url));
    if (network != 'pinterest') {
      showPinSnack(
        context,
        'Por ahora el MVP descarga Pinterest. ${networkLabel(network)} llega en la siguiente fase.',
        error: true,
      );
    }
    final preview = await app.analyze(url);
    if (!mounted) return;
    if (preview == null) {
      showPinSnack(
        context,
        app.error ?? 'No pude analizar ese enlace.',
        error: true,
      );
      return;
    }
    widget.onAnalyzed(preview);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final supported = network == 'pinterest';

    return SurfaceCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.link_rounded, color: scheme.primary, size: 20),
              const SizedBox(width: 8),
              Text('Pega el enlace', style: theme.textTheme.titleMedium),
              const Spacer(),
              if (network != 'unknown')
                NetworkBadge(
                  label: networkLabel(network),
                  icon: supported ? Icons.push_pin_rounded : Icons.schedule_rounded,
                  color: supported ? PinColors.accent : PinColors.amber,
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
            onSubmitted: (_) => analyze(),
            onChanged: (value) {
              setState(() => network = detectNetwork(value));
            },
            decoration: InputDecoration(
              hintText: 'pinterest.com/pin/... o un tablero',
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
              onPressed: app.analyzing ? null : analyze,
              icon: app.analyzing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.auto_awesome_rounded, size: 20),
              label: Text(
                app.analyzing ? 'Analizando…' : 'Analizar enlace',
              ),
            ),
          ),
          if (!widget.compact) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    supported
                        ? 'Detecta pines, videos, GIFs y tableros completos.'
                        : 'El analizador de Pinterest está activo ahora.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  supported ? Icons.verified_rounded : Icons.info_outline_rounded,
                  size: 16,
                  color: supported ? PinColors.mint : scheme.onSurfaceVariant,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
