import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/erros.dart';
import '../exportar/rasterizar_pdf.dart';

export '../exportar/rasterizar_pdf.dart' show rasterizarPdf, RasterizadorPdf;

/// Mostra o documento original (PDF oficial) dentro da tela, página por
/// página. [carregar] busca os bytes; o resultado fica guardado enquanto a
/// tela estiver aberta.
class VisualizacaoOriginal extends StatefulWidget {
  const VisualizacaoOriginal({
    super.key,
    required this.carregar,
    this.aoBaixar,
    this.alternativa,
  });

  final Future<Uint8List> Function() carregar;
  final VoidCallback? aoBaixar;

  /// Mostrado embaixo do aviso quando o original não vem (ex.: o texto).
  final Widget? alternativa;

  @override
  State<VisualizacaoOriginal> createState() => _VisualizacaoOriginalState();
}

class _VisualizacaoOriginalState extends State<VisualizacaoOriginal> {
  final _paginas = <Uint8List>[];
  bool _carregando = true;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _abrir();
  }

  Future<void> _abrir() async {
    setState(() {
      _carregando = true;
      _erro = null;
      _paginas.clear();
    });
    try {
      final pdf = await widget.carregar();
      await for (final png in rasterizarPdf(pdf)) {
        if (!mounted) return;
        setState(() => _paginas.add(png));
      }
      if (_paginas.isEmpty) _erro = 'O documento original veio vazio.';
    } on ApiException catch (e) {
      _erro = e.mensagem;
    } catch (_) {
      _erro = 'Não consegui mostrar o documento original aqui, doutor.';
    }
    if (mounted) setState(() => _carregando = false);
  }

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return Column(
      key: const Key('visualizacao-original'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, png) in _paginas.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: cores.outlineVariant),
                color: Colors.white,
              ),
              child: Image.memory(
                png,
                key: ValueKey('original-pagina-${i + 1}'),
                fit: BoxFit.fitWidth,
                semanticLabel: 'Página ${i + 1} do documento original',
                gaplessPlayback: true,
              ),
            ),
          ),
        if (_carregando)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Column(
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 12),
                Text(
                  _paginas.isEmpty
                      ? 'Buscando o documento original...'
                      : 'Carregando as outras páginas...',
                ),
              ],
            ),
          ),
        if (_erro case final erro?)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              children: [
                Icon(Icons.description_outlined, color: cores.error),
                const SizedBox(height: 8),
                Text(erro, textAlign: TextAlign.center),
                const SizedBox(height: 8),
                TextButton.icon(
                  key: const Key('original-tentar-de-novo'),
                  onPressed: _abrir,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Tentar de novo'),
                ),
                if (widget.alternativa case final alt?) ...[
                  const SizedBox(height: 8),
                  alt,
                ],
              ],
            ),
          ),
        if (!_carregando && _erro == null && widget.aoBaixar != null)
          Align(
            child: TextButton.icon(
              key: const Key('original-baixar'),
              onPressed: widget.aoBaixar,
              icon: const Icon(Icons.download),
              label: const Text('Baixar documento original'),
            ),
          ),
      ],
    );
  }
}
