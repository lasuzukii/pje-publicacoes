import 'dart:async';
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
    this.abrirNoPje,
    this.tempoLimite = const Duration(seconds: 40),
  });

  final Future<Uint8List> Function() carregar;
  final VoidCallback? aoBaixar;

  /// Mostrado embaixo do aviso quando o original não vem (ex.: o texto).
  final Widget? alternativa;

  /// Abre a publicação no site do PJe; aparece junto do aviso de erro.
  final VoidCallback? abrirNoPje;

  /// Se o documento não aparecer nesse tempo, mostra o aviso de erro.
  final Duration tempoLimite;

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

  Timer? _relogio;
  int _tentativa = 0;

  @override
  void dispose() {
    _relogio?.cancel();
    super.dispose();
  }

  Future<void> _abrir() async {
    final tentativa = ++_tentativa;
    setState(() {
      _carregando = true;
      _erro = null;
      _paginas.clear();
    });
    // Se nada aparecer a tempo, avisa e deixa tentar de novo ou abrir no PJe.
    _relogio?.cancel();
    _relogio = Timer(widget.tempoLimite, () {
      if (!mounted || tentativa != _tentativa || !_carregando) return;
      if (_paginas.isNotEmpty) return;
      _tentativa++;
      setState(() {
        _carregando = false;
        _erro = 'O documento original está demorando demais para abrir, chefe.';
      });
    });
    String? erro;
    try {
      final pdf = await widget.carregar();
      if (tentativa != _tentativa) return;
      await for (final png in rasterizarPdf(pdf)) {
        if (!mounted || tentativa != _tentativa) return;
        setState(() => _paginas.add(png));
      }
      if (_paginas.isEmpty) erro = 'O documento original veio vazio.';
    } on ApiException catch (e) {
      erro = e.mensagem;
    } catch (_) {
      erro = 'Não consegui mostrar o documento original aqui, chefe.';
    }
    if (tentativa != _tentativa) return;
    _relogio?.cancel();
    if (mounted) {
      setState(() {
        _erro = erro;
        _carregando = false;
      });
    }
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
                if (widget.abrirNoPje case final abrir?)
                  TextButton.icon(
                    key: const Key('original-abrir-pje'),
                    onPressed: abrir,
                    icon: const Icon(Icons.open_in_new),
                    label: const Text('Abrir no site do PJe'),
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
